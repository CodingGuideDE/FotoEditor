#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Curves: tone curves (RGB, R, G, B) followed by color curves (Hue vs Hue, Hue vs Saturation,
// Hue vs Luminance, Luminance vs Saturation).
//
// All curves arrive as one lookup image, `width` × 2 pixels, sampled at evenly spaced x from
// 0 to 1 (ParameterMapping.curves):
//   row 0: tone curves per channel (r, g, b), RGB curve already applied. Input and output are
//          gamma-encoded (sRGB transfer function), so the curve acts on perceived brightness
//          like in other editors. Values outside 0…1 (HDR, negative) continue with the slope
//          at the end of the curve instead of being clipped.
//   row 1: color curves: r = hue rotation (radians) per OKLCh hue, g = chroma factor per hue,
//          b = relative lightness change per hue, a = chroma factor per OKLab lightness.
//
// Color curves work in OKLCh like the HSL kernel: hue-based changes fade out towards grey,
// where hue is undefined, and the result is kept inside the RGB gamut of the input.

namespace fotocurves {
    constant float kTwoPi = 6.2831853f;
    /// Same as the HSL kernel: lightness change at ±1 for middle tones (L = 0.5 moves by ±0.15).
    constant float kLuminanceStrength = 0.3f;
    /// Below this chroma a colour counts as grey for hue-based changes.
    constant float kGreyChroma = 0.04f;

    inline float encode(float v) {
        float a = abs(v);
        float e = a <= 0.0031308f ? a * 12.92f : 1.055f * pow(a, 1.0f / 2.4f) - 0.055f;
        return sign(v) * e;
    }

    inline float decode(float v) {
        float a = abs(v);
        float d = a <= 0.04045f ? a / 12.92f : pow((a + 0.055f) / 1.055f, 2.4f);
        return sign(v) * d;
    }

    inline float4 lookup(coreimage::sampler lut, float x, float row, float width) {
        float px = clamp(x, 0.0f, 1.0f) * (width - 1.0f) + 0.5f;
        return lut.sample(lut.transform(float2(px, row + 0.5f)));
    }

    /// Tone curve for one channel, continued linearly outside 0…1.
    inline float tone(coreimage::sampler lut, float value, int channel, float width) {
        float x = encode(value);
        float step = 1.0f / (width - 1.0f);
        float y;
        if (x < 0.0f) {
            float y0 = lookup(lut, 0.0f, 0.0f, width)[channel];
            float y1 = lookup(lut, step, 0.0f, width)[channel];
            y = y0 + x * (y1 - y0) / step;
        } else if (x > 1.0f) {
            float y0 = lookup(lut, 1.0f - step, 0.0f, width)[channel];
            float y1 = lookup(lut, 1.0f, 0.0f, width)[channel];
            y = y1 + (x - 1.0f) * (y1 - y0) / step;
        } else {
            y = lookup(lut, x, 0.0f, width)[channel];
        }
        return decode(y);
    }

    inline float3 signedCbrt(float3 x) { return sign(x) * pow(abs(x), 1.0f / 3.0f); }

    inline float3 linearSRGBToOklab(float3 c) {
        float3 lms = float3(0.4122214708f * c.r + 0.5363325363f * c.g + 0.0514459929f * c.b,
                            0.2119034982f * c.r + 0.6806995451f * c.g + 0.1073969566f * c.b,
                            0.0883024619f * c.r + 0.2817188376f * c.g + 0.6299787005f * c.b);
        float3 q = signedCbrt(lms);
        return float3(0.2104542553f * q.x + 0.7936177850f * q.y - 0.0040720468f * q.z,
                      1.9779984951f * q.x - 2.4285922050f * q.y + 0.4505937099f * q.z,
                      0.0259040371f * q.x + 0.7827717662f * q.y - 0.8086757660f * q.z);
    }

    inline float3 oklabToLinearSRGB(float3 lab) {
        float3 q = float3(lab.x + 0.3963377774f * lab.y + 0.2158037573f * lab.z,
                          lab.x - 0.1055613458f * lab.y - 0.0638541728f * lab.z,
                          lab.x - 0.0894841775f * lab.y - 1.2914855480f * lab.z);
        float3 lms = q * q * q;
        return float3( 4.0767416621f * lms.x - 3.3077115913f * lms.y + 0.2309699292f * lms.z,
                      -1.2684380046f * lms.x + 2.6097574011f * lms.y - 0.3413193965f * lms.z,
                      -0.0041960863f * lms.x - 0.7034186147f * lms.y + 1.7076147010f * lms.z);
    }

    inline bool inGamut(float3 c, float lower, float upper) {
        return all(c >= lower) && all(c <= upper);
    }
}

extern "C" [[stitchable]] float4 fotoCurves(coreimage::sampler src, coreimage::sampler lut,
                                            float width, float applyTone, float applyColor,
                                            coreimage::destination dest)
{
    using namespace fotocurves;

    float4 premultiplied = src.sample(src.coord());
    // Core Image passes premultiplied colour. Edit the colour itself and multiply alpha back in,
    // so empty pixels (e.g. the corners of a straightened photo) stay empty and soft edges are
    // edited like the opaque colour they cover.
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);
    float3 rgb = s.rgb;

    if (applyTone > 0.5f) {
        rgb = float3(tone(lut, rgb.r, 0, width), tone(lut, rgb.g, 1, width), tone(lut, rgb.b, 2, width));
    }
    if (applyColor < 0.5f) {
        return coreimage::premultiply(float4(rgb, s.a));
    }

    float3 lab = linearSRGBToOklab(rgb);
    float chroma = length(lab.yz);
    float hue = atan2(lab.z, lab.y);
    if (hue < 0.0f) { hue += kTwoPi; }
    float l = lab.x;

    float4 byHue = lookup(lut, hue / kTwoPi, 1.0f, width);
    float byLightness = lookup(lut, l, 1.0f, width).a;
    float colourfulness = smoothstep(0.0f, kGreyChroma, chroma);

    float newHue = hue + byHue.r * colourfulness;
    float newChroma = chroma * max(1.0f + (byHue.g - 1.0f) * colourfulness, 0.0f) * max(byLightness, 0.0f);
    float t = clamp(l, 0.0f, 1.0f);
    float newL = l + 2.0f * kLuminanceStrength * clamp(byHue.b, -1.0f, 1.0f) * colourfulness * l * (1.0f - t);

    float2 ab = newChroma * float2(cos(newHue), sin(newHue));
    float3 result = oklabToLinearSRGB(float3(newL, ab));

    float lowerBound = min(0.0f, min(rgb.r, min(rgb.g, rgb.b)));
    float upperBound = max(1.0f, max(rgb.r, max(rgb.g, rgb.b)));
    if (!inGamut(result, lowerBound, upperBound)) {
        // Keep hue and lightness, give up chroma until the colour fits.
        float inside = 0.0f;
        float outside = 1.0f;
        for (int i = 0; i < 10; i++) {
            float mid = 0.5f * (inside + outside);
            if (inGamut(oklabToLinearSRGB(float3(newL, ab * mid)), lowerBound, upperBound)) { inside = mid; } else { outside = mid; }
        }
        result = oklabToLinearSRGB(float3(newL, ab * inside));
    }
    return coreimage::premultiply(float4(result, s.a));
}

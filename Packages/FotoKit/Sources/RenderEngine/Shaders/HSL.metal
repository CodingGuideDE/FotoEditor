#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// HSL: hue, saturation and luminance for eight colour ranges.
//
// Works in OKLCh (polar OKLab) because its hue angle is perceptually even and its lightness is
// independent of chroma, so "Blue luminance" darkens a sky without shifting its hue and
// "Red saturation" changes colourfulness only.
//
// Band centres are the OKLab hues of the sRGB reference colours red (1,0,0), orange (1,½,0),
// yellow, green, aqua (0,1,1), blue, purple (½,0,1) and magenta. A pixel belongs to the two
// bands its hue lies between, with cosine weights that add up to 1, so adjustments blend
// smoothly and a slider never produces a hard edge in a gradient.
//
// Greys have no hue: the luminance change fades out for low chroma; hue and saturation
// changes vanish there by themselves. The result is kept inside the RGB gamut of the input.
//
// Arguments are per band, packed into float4 pairs (bands 0–3, 4–7):
//   hue shift in radians, relative chroma change −1…+1, relative lightness change −1…+1.
//
// Picked color ranges (pipette, up to four slots) add their own shift on top of the bands.
// Each is a soft ellipsoid in OKLCh around the picked color: a pixel's weight falls smoothly
// from 1 at the picked color to 0 at normalized distance 1, measured in hue, chroma and
// lightness. Per slot: centre (L, C, h, hue half-width; 0 = ignore hue), widths (chroma,
// lightness half-width), effect (hue shift, chroma change, lightness change). An all-zero
// effect marks an unused slot.

namespace fotoeditor {
    constant float kBandCentres[8] = {
        0.5096f,  // red      29.2°
        0.9215f,  // orange   52.8°
        1.9164f,  // yellow  109.8°
        2.4871f,  // green   142.5°
        3.3999f,  // aqua    194.8°
        4.6094f,  // blue    264.1°
        5.1278f,  // purple  293.8°
        5.7317f,  // magenta 328.4°
    };
    constant float kTwoPi = 6.2831853f;
    /// Lightness change at ±100 for middle tones (L = 0.5 moves by ±0.15).
    constant float kLuminanceStrength = 0.3f;
    /// Below this chroma a colour counts as grey for the luminance change.
    constant float kGreyChroma = 0.04f;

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

    inline float bandValue(float4 low, float4 high, int band) {
        return band < 4 ? low[band] : high[band - 4];
    }

    /// Adds the weighted effect of one picked color range to `shift` (hue, chroma, lightness).
    inline void addColorRange(thread float3 &shift, float l, float chroma, float hue,
                              float4 centre, float2 widths, float3 effect) {
        if (all(effect == 0.0f)) { return; }
        float dh = 0.0f;
        if (centre.w > 0.0f) {
            float delta = hue - centre.z;
            delta -= kTwoPi * floor((delta + M_PI_F) / kTwoPi);   // wrap to −π…π
            dh = delta / centre.w;
        }
        float dc = (chroma - centre.y) / widths.x;
        float dl = (l - centre.x) / widths.y;
        float distance = sqrt(dh * dh + dc * dc + dl * dl);
        float weight = 1.0f - smoothstep(0.0f, 1.0f, distance);
        // For a coloured pick, near-greys have no reliable hue: fade them out.
        if (centre.w > 0.0f) { weight *= smoothstep(0.0f, kGreyChroma, chroma); }
        shift += weight * effect;
    }
}

extern "C" [[stitchable]] float4 fotoHSL(coreimage::sample_t premultiplied,
                                         float4 hueLow, float4 hueHigh,
                                         float4 saturationLow, float4 saturationHigh,
                                         float4 luminanceLow, float4 luminanceHigh,
                                         float4 range0Centre, float2 range0Widths, float3 range0Effect,
                                         float4 range1Centre, float2 range1Widths, float3 range1Effect,
                                         float4 range2Centre, float2 range2Widths, float3 range2Effect,
                                         float4 range3Centre, float2 range3Widths, float3 range3Effect)
{
    using namespace fotoeditor;
    // Core Image passes premultiplied colour. Edit the colour itself and multiply alpha back in,
    // so empty pixels (e.g. the corners of a straightened photo) stay empty and soft edges are
    // edited like the opaque colour they cover.
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);

    float3 lab = linearSRGBToOklab(s.rgb);
    float chroma = length(lab.yz);
    float hue = atan2(lab.z, lab.y);
    if (hue < 0.0f) { hue += kTwoPi; }
    float l = lab.x;

    float3 rangeShift = float3(0.0f);
    addColorRange(rangeShift, l, chroma, hue, range0Centre, range0Widths, range0Effect);
    addColorRange(rangeShift, l, chroma, hue, range1Centre, range1Widths, range1Effect);
    addColorRange(rangeShift, l, chroma, hue, range2Centre, range2Widths, range2Effect);
    addColorRange(rangeShift, l, chroma, hue, range3Centre, range3Widths, range3Effect);

    if (chroma < 1e-5f && rangeShift.z == 0.0f) {
        return premultiplied;   // grey: no hue, nothing to do
    }

    // Find the two neighbouring band centres (cyclic) and blend between them.
    int lower = 7;
    for (int i = 0; i < 8; i++) {
        if (hue >= kBandCentres[i]) { lower = i; }
    }
    int upper = (lower + 1) % 8;
    float start = kBandCentres[lower];
    float span = kBandCentres[upper] - start;
    if (span <= 0.0f) { span += kTwoPi; }
    float offset = hue - start;
    if (offset < 0.0f) { offset += kTwoPi; }
    float upperWeight = 0.5f - 0.5f * cos(M_PI_F * clamp(offset / span, 0.0f, 1.0f));
    float lowerWeight = 1.0f - upperWeight;

    float hueShift = lowerWeight * bandValue(hueLow, hueHigh, lower) + upperWeight * bandValue(hueLow, hueHigh, upper);
    float saturation = lowerWeight * bandValue(saturationLow, saturationHigh, lower)
        + upperWeight * bandValue(saturationLow, saturationHigh, upper);
    float luminance = lowerWeight * bandValue(luminanceLow, luminanceHigh, lower)
        + upperWeight * bandValue(luminanceLow, luminanceHigh, upper);

    // Bands fade their luminance out towards grey; ranges already weight by their own region.
    float colourfulness = smoothstep(0.0f, kGreyChroma, chroma);
    hueShift += rangeShift.x;
    saturation += rangeShift.y;
    luminance = luminance * colourfulness + rangeShift.z;

    float newHue = hue + hueShift;
    float newChroma = chroma * max(1.0f + saturation, 0.0f);
    float t = clamp(l, 0.0f, 1.0f);
    // Same bow as in colour grading: black and white stay, tones keep their order.
    float newL = l + 2.0f * kLuminanceStrength * clamp(luminance, -1.0f, 1.0f) * l * (1.0f - t);

    float2 ab = newChroma * float2(cos(newHue), sin(newHue));
    float3 result = oklabToLinearSRGB(float3(newL, ab));

    float lowerBound = min(0.0f, min(s.r, min(s.g, s.b)));
    float upperBound = max(1.0f, max(s.r, max(s.g, s.b)));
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

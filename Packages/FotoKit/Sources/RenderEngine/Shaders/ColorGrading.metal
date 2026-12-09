#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Color grading: color wheels for shadows, midtones, highlights and global.
//
// Works in OKLab (perceptually uniform): each wheel adds a colour offset (a, b) and a lightness
// change, weighted by how much the pixel belongs to the wheel's tonal range. Ranges are chosen
// by OKLab lightness L with soft transitions (balance moves them, blending widens them); the
// three range weights always add up to 1, so a colour applied to all three wheels looks like
// the global wheel.
//
// The colour offset is scaled by √L: black stays black, but shadows still take a clearly
// visible tint (a linear scale left the shadow wheel almost without effect). The result is kept inside the RGB gamut by reducing only the
// added colour (hue of the grade is kept, lightness is kept).
//
// Wheel arguments: float3(a, b, lightness change −1…+1).
// ranges: float3(shadow edge, highlight edge, transition half-width) in OKLab L.

namespace fotoeditor {
    /// Lightness change at ±100 for middle tones (L = 0.5 moves by ±0.125).
    constant float kLightnessStrength = 0.25f;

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

extern "C" [[stitchable]] float4 fotoColorGrading(coreimage::sample_t premultiplied,
                                                  float3 shadows,
                                                  float3 midtones,
                                                  float3 highlights,
                                                  float3 global,
                                                  float3 ranges)
{
    using namespace fotoeditor;
    // Core Image passes premultiplied colour. Edit the colour itself and multiply alpha back in,
    // so empty pixels (e.g. the corners of a straightened photo) stay empty and soft edges are
    // edited like the opaque colour they cover.
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);

    float3 lab = linearSRGBToOklab(s.rgb);
    float l = lab.x;
    float t = clamp(l, 0.0f, 1.0f);

    // Range weights. Shadows fade out around the shadow edge, highlights fade in around the
    // highlight edge, midtones take the rest. If wide transitions overlap, shadows and
    // highlights are scaled down so the weights never exceed 1 in total.
    float width = max(ranges.z, 1e-3f);
    float shadowWeight = 1.0f - smoothstep(ranges.x - width, ranges.x + width, t);
    float highlightWeight = smoothstep(ranges.y - width, ranges.y + width, t);
    float outer = shadowWeight + highlightWeight;
    if (outer > 1.0f) {
        shadowWeight /= outer;
        highlightWeight /= outer;
    }
    float midtoneWeight = 1.0f - shadowWeight - highlightWeight;

    float3 grade = shadowWeight * shadows + midtoneWeight * midtones + highlightWeight * highlights + global;

    // Lightness: a bow through (0, 0) and (1, 1), so black and white stay put, nothing clips,
    // and the order of tones is kept (slope ≥ 1 − 2·kLightnessStrength > 0).
    float newL = l + 2.0f * kLightnessStrength * grade.z * l * (1.0f - t);
    // Colour: offset ∝ √L – zero at black, rising quickly so shadows can be tinted strongly.
    float2 offset = grade.xy * sqrt(t);

    float3 result = oklabToLinearSRGB(float3(newL, lab.yz + offset));

    float lower = min(0.0f, min(s.r, min(s.g, s.b)));
    float upper = max(1.0f, max(s.r, max(s.g, s.b)));
    if (!inGamut(result, lower, upper)) {
        // Reduce the added colour until it fits. If even the ungraded colour at the new
        // lightness is out of gamut, also pull its own chroma in.
        float3 base = oklabToLinearSRGB(float3(newL, lab.yz));
        float chromaScale = 1.0f;
        if (!inGamut(base, lower, upper)) {
            float inside = 0.0f;
            float outside = 1.0f;
            for (int i = 0; i < 10; i++) {
                float mid = 0.5f * (inside + outside);
                if (inGamut(oklabToLinearSRGB(float3(newL, lab.yz * mid)), lower, upper)) { inside = mid; } else { outside = mid; }
            }
            chromaScale = inside;
        }
        float inside = 0.0f;
        float outside = 1.0f;
        for (int i = 0; i < 10; i++) {
            float mid = 0.5f * (inside + outside);
            float3 candidate = oklabToLinearSRGB(float3(newL, lab.yz * chromaScale + offset * mid));
            if (inGamut(candidate, lower, upper)) { inside = mid; } else { outside = mid; }
        }
        result = oklabToLinearSRGB(float3(newL, lab.yz * chromaScale + offset * inside));
    }
    return coreimage::premultiply(float4(result, s.a));
}

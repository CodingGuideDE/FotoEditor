#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Global colour adjustments: vibrance and saturation.
//
// Works in OKLab (Björn Ottosson, 2020) because it is perceptually uniform: scaling the
// chroma (a, b) at constant L changes only the colourfulness. Perceived lightness and hue stay
// the same, unlike a saturation in linear RGB, which makes blues brighter and shifts them
// towards purple. Input and output are linear extended sRGB (ADR-007).
//
//   - Saturation  scales the chroma of all colours uniformly (0 = greyscale, 2 = double).
//   - Vibrance    > 0 boosts muted colours more than saturated ones and protects skin tones;
//                 < 0 mutes muted colours first, strongly saturated colours keep some colour.
//
// Increasing chroma is limited to the RGB gamut of the input, so saturated colours never clip
// into negative channels or beyond white (that would change hue and brightness).

namespace fotoeditor {
    /// Chroma treated as "fully saturated" for vibrance weighting (≈ sRGB primaries).
    constant float kVibranceReferenceChroma = 0.30f;
    /// OKLab hue of typical skin tones (radians, ≈ 60°) and the half-width of the protected range.
    constant float kSkinHue = 1.05f;
    constant float kSkinHueHalfWidth = 0.6f;
    /// Share of the vibrance boost removed at the centre of the skin range.
    constant float kSkinProtection = 0.6f;
    /// At vibrance −1, a fully saturated colour keeps this share of its chroma.
    constant float kVibranceMinimumKeep = 0.5f;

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

extern "C" [[stitchable]] float4 fotoColor(coreimage::sample_t premultiplied, float saturation, float vibrance)
{
    using namespace fotoeditor;
    // Core Image passes premultiplied colour. Edit the colour itself and multiply alpha back in,
    // so empty pixels (e.g. the corners of a straightened photo) stay empty and soft edges are
    // edited like the opaque colour they cover.
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);

    float3 lab = linearSRGBToOklab(s.rgb);
    float chroma = length(lab.yz);
    if (chroma < 1e-6f) {
        return premultiplied;   // neutral grey: nothing to do
    }

    float relativeChroma = clamp(chroma / kVibranceReferenceChroma, 0.0f, 1.0f);
    float vibranceFactor;
    if (vibrance >= 0.0f) {
        float hue = atan2(lab.z, lab.y);
        float distance = abs(hue - kSkinHue);
        float skin = distance < kSkinHueHalfWidth ? 0.5f + 0.5f * cos(M_PI_F * distance / kSkinHueHalfWidth) : 0.0f;
        vibranceFactor = 1.0f + vibrance * (1.0f - relativeChroma) * (1.0f - kSkinProtection * skin);
    } else {
        vibranceFactor = 1.0f + vibrance * (1.0f - kVibranceMinimumKeep * relativeChroma);
    }
    float scale = max(saturation * vibranceFactor, 0.0f);

    float3 result = oklabToLinearSRGB(float3(lab.x, lab.yz * scale));

    if (scale > 1.0f) {
        // Keep within the input's gamut: never below 0 (or the input's minimum if it already was
        // out of gamut) and never brighter than white (or the input's maximum for HDR values).
        float lower = min(0.0f, min(s.r, min(s.g, s.b)));
        float upper = max(1.0f, max(s.r, max(s.g, s.b)));
        if (!inGamut(result, lower, upper)) {
            float inside = 1.0f;
            float outside = scale;
            for (int i = 0; i < 10; i++) {
                float mid = 0.5f * (inside + outside);
                float3 candidate = oklabToLinearSRGB(float3(lab.x, lab.yz * mid));
                if (inGamut(candidate, lower, upper)) { inside = mid; } else { outside = mid; }
            }
            result = oklabToLinearSRGB(float3(lab.x, lab.yz * inside));
        }
    }
    return coreimage::premultiply(float4(result, s.a));
}

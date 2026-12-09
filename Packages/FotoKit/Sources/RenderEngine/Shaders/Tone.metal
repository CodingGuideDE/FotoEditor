#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Global tone adjustments: whites/blacks, shadows/highlights, contrast.
//
// Input is linear extended sRGB (the pipeline working space, ADR-007). The curves work in a
// perceptual (gamma 2.2) encoding so that slider steps feel even. Each slider only acts on its
// own tonal range:
//
//   - Contrast    S-curve that pivots at middle grey (18 % linear). Black, white and middle grey
//                 stay fixed, so contrast never changes the overall brightness.
//   - Shadows     acts below middle grey only; black stays black.
//   - Highlights  acts above middle grey only; white stays white.
//   - Blacks      acts on the darkest tones, moves the black point.
//   - Whites      acts on the brightest tones, moves the white point.
//
// Whites, blacks, shadows and highlights select pixels by their perceived lightness (OKLab L),
// so a bright saturated sky is not treated as a shadow. Contrast is applied to the channels
// hue-preservingly (see step B in the kernel). Both parts keep hue and never push a channel
// past white.
//
// All parameters are in −1…+1. Values outside 0…1 (HDR / RAW headroom) are continued smoothly.
//
// TODO(M1): evaluate local tone mapping for highlights/shadows (CIHighlightShadowAdjust-like).

namespace fotoeditor {
    constant float kGamma = 2.2f;
    /// Middle grey (0.18 linear) in the gamma 2.2 encoding.
    constant float kMiddleGrey = 0.45865f;

    // Tonal ranges and strengths. Each strength is chosen so that the curve stays strictly
    // monotonic at ±100 (checked by RenderPipelineTests.toneCurveIsMonotonic).
    constant float kShadowRangeEnd = 0.5f;       // shadows act on 0…0.5
    constant float kHighlightRangeStart = 0.5f;  // highlights act on 0.5…1
    constant float kLiftStrength = 0.18f;        // shadows > 0, highlights < 0 (u·(1−u)² shape)
    constant float kSoftStrength = 0.13f;        // shadows < 0, highlights > 0 (u²·(1−u)² shape)
    constant float kWhitesStrength = 0.20f;
    constant float kBlacksStrength = 0.15f;

    inline float3 toPerceptual(float3 x) { return sign(x) * pow(abs(x), 1.0f / kGamma); }
    inline float3 toLinear(float3 x) { return sign(x) * pow(abs(x), kGamma); }

    /// Bump that is 0 at u = 0 and u = 1 with a steep side at 0, peaking at u = 1/3 (max 1).
    inline float steepBump(float u) { return 6.75f * u * (1.0f - u) * (1.0f - u); }
    /// Symmetric bump with zero slope at both ends, peaking at u = 1/2 (max 1).
    inline float softBump(float u) { return 16.0f * u * u * (1.0f - u) * (1.0f - u); }

    /// Lower half of a smoothstep normalised to 0…1: f(0) = 0, f(1) = 1, f'(0) = 0, f'(1) = 1.5.
    inline float halfS(float u) { return 0.5f * u * u * (3.0f - u); }

    /// Whites/blacks and shadows/highlights on a tone value (gamma 2.2 encoded lightness).
    inline float rangeCurve(float x, float highlights, float shadows, float whites, float blacks) {
        // 1. Whites / blacks: end-weighted offsets. Whites continue linearly (C1) above 1 so
        //    HDR headroom is pulled in or pushed out consistently.
        float t = clamp(x, 0.0f, 1.0f);
        float t2 = t * t;
        float whiteWeight = x > 1.0f ? 1.0f + 4.0f * (x - 1.0f) : t2 * t2;
        float s = 1.0f - t;
        float s2 = s * s;
        x += kWhitesStrength * whites * whiteWeight + kBlacksStrength * blacks * s2 * s2;

        // 2. Shadows / highlights: bumps limited to their half of the tonal range.
        t = clamp(x, 0.0f, 1.0f);
        if (shadows != 0.0f && t < kShadowRangeEnd) {
            float u = t / kShadowRangeEnd;
            x += shadows > 0.0f ? kLiftStrength * shadows * steepBump(u)
                                : kSoftStrength * shadows * softBump(u);
        }
        if (highlights != 0.0f && t > kHighlightRangeStart) {
            // Mirrored: u runs from 0 at white down to 1 at the range start.
            float u = (1.0f - t) / (1.0f - kHighlightRangeStart);
            x += highlights < 0.0f ? kLiftStrength * highlights * steepBump(u)
                                   : kSoftStrength * highlights * softBump(u);
        }
        return x;
    }

    /// Contrast: blend towards (c > 0) or away from (c < 0) an S-curve through (0, 0),
    /// (middle grey, middle grey) and (1, 1). The slope at the pivot is continuous.
    inline float contrastCurve(float x, float contrast) {
        float t = clamp(x, 0.0f, 1.0f);
        float sCurve = t < kMiddleGrey
            ? kMiddleGrey * halfS(t / kMiddleGrey)
            : 1.0f - (1.0f - kMiddleGrey) * halfS((1.0f - t) / (1.0f - kMiddleGrey));
        return x + contrast * (sCurve - t);
    }

    /// Perceived lightness as a gamma 2.2 tone value: OKLab L of the colour, expressed as the
    /// gamma-encoded value of a grey with the same L. Unlike a Rec. 709 luma this rates
    /// saturated blues and reds by how bright they actually look.
    inline float toneValue(float3 linearRGB) {
        float3 lms = float3(0.4122214708f * linearRGB.r + 0.5363325363f * linearRGB.g + 0.0514459929f * linearRGB.b,
                            0.2119034982f * linearRGB.r + 0.6806995451f * linearRGB.g + 0.1073969566f * linearRGB.b,
                            0.0883024619f * linearRGB.r + 0.2817188376f * linearRGB.g + 0.6299787005f * linearRGB.b);
        float3 q = sign(lms) * pow(abs(lms), 1.0f / 3.0f);
        float lightness = 0.2104542553f * q.x + 0.7936177850f * q.y - 0.0040720468f * q.z;
        // Y = L³ for a grey, gamma value = Y^(1/2.2).
        return sign(lightness) * pow(abs(lightness), 3.0f / kGamma);
    }
}

extern "C" [[stitchable]] float4 fotoTone(coreimage::sample_t premultiplied,
                                          float contrast,
                                          float highlights,
                                          float shadows,
                                          float whites,
                                          float blacks)
{
    using namespace fotoeditor;
    // Core Image passes premultiplied colour. Edit the colour itself and multiply alpha back in,
    // so empty pixels (e.g. the corners of a straightened photo) stay empty and soft edges are
    // edited like the opaque colour they cover.
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);

    float3 p = toPerceptual(s.rgb);

    // A. Range sliders follow the pixel's perceived lightness v. The change is applied as a
    //    gain on the gamma-encoded RGB, which keeps the hue and the relative saturation.
    //    Because OKLab L is homogeneous (L(k·c) = k^⅓·L(c)), a gain g on gamma RGB scales v by g.
    if (highlights != 0.0f || shadows != 0.0f || whites != 0.0f || blacks != 0.0f) {
        float upper = max(1.0f, max(p.r, max(p.g, p.b)));
        float v = toneValue(s.rgb);
        float newV = rangeCurve(v, highlights, shadows, whites, blacks);
        if (v > 1e-4f) {
            p *= max(newV, 0.0f) / v;
        } else {
            p += newV - v;   // near black: additive, avoids dividing by ~0
        }
        // A brightened saturated colour must not push a channel past white: blend towards the
        // grey of the same tone value instead (keeps lightness and hue, gives up saturation).
        float top = max(p.r, max(p.g, p.b));
        if (top > upper) {
            float grey = min(max(newV, 0.0f), upper);
            p = grey + (p - grey) * ((upper - grey) / max(top - grey, 1e-6f));
        }
    }

    // B. Contrast is a global S-curve and is applied hue-preserving to the channels, like the
    //    RGB tone operator of the Adobe DNG reference implementation: max and min channel go
    //    through the curve, the middle channel keeps its relative position between them. This
    //    never clips a saturated channel and slightly increases saturation, as in other editors.
    if (contrast != 0.0f) {
        float hi = max(p.r, max(p.g, p.b));
        float lo = min(p.r, min(p.g, p.b));
        float newHi = contrastCurve(hi, contrast);
        float newLo = contrastCurve(lo, contrast);
        float range = hi - lo;
        p = range > 1e-5f ? newLo + (p - lo) * ((newHi - newLo) / range) : float3(newHi);
    }
    return coreimage::premultiply(float4(toLinear(p), s.a));
}

#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Global tone adjustments: whites/blacks, shadows/highlights, contrast.
//
// Input is linear extended sRGB (the pipeline working space, ADR-007). Tone operations
// act on luminance in a perceptual (gamma 2.2) encoding so that slider steps feel even,
// and are re-applied to RGB as a luminance ratio to avoid hue shifts.
//
// All parameters are in −1…+1. Values outside 0…1 (HDR / RAW headroom) pass through the
// curve-shaped parts unchanged so the curves stay continuous.
//
// TODO(M1): evaluate local tone mapping for highlights/shadows (CIHighlightShadowAdjust-like).

namespace fotoeditor {
    constant float kGamma = 2.2f;
    constant float3 kLumaWeights = float3(0.2126f, 0.7152f, 0.0722f);   // Rec. 709

    inline float3 toPerceptual(float3 x) { return sign(x) * pow(abs(x), 1.0f / kGamma); }
    inline float3 toLinear(float3 x) { return sign(x) * pow(abs(x), kGamma); }
}

extern "C" [[stitchable]] float4 fotoTone(coreimage::sample_t s,
                                          float contrast,
                                          float highlights,
                                          float shadows,
                                          float whites,
                                          float blacks)
{
    using namespace fotoeditor;

    float3 p = toPerceptual(s.rgb);
    float l0 = dot(p, kLumaWeights);
    float l = l0;

    // 1. Levels: blacks > 0 lifts the black point, whites > 0 pulls the white point down (brighter).
    float blackPoint = -0.10f * blacks;
    float whitePoint = 1.0f - 0.20f * whites;
    l = (l - blackPoint) / (whitePoint - blackPoint);

    // 2. Shadows / highlights as bumps that vanish at 0 and 1 (pure black/white stay put).
    //    6.75·t·(1−t)² peaks at t = 1/3, 6.75·t²·(1−t) peaks at t = 2/3. The 0.14 factor keeps
    //    the curve monotonic at full strength.
    float t = clamp(l, 0.0f, 1.0f);
    float shadowWeight = 6.75f * t * (1.0f - t) * (1.0f - t);
    float highlightWeight = 6.75f * t * t * (1.0f - t);
    l += 0.14f * (shadows * shadowWeight + highlights * highlightWeight);

    // 3. Contrast: blend towards (c > 0) or away from (c < 0) a smoothstep S-curve pivoting at 0.5.
    t = clamp(l, 0.0f, 1.0f);
    l += contrast * (smoothstep(0.0f, 1.0f, t) - t);

    // Re-apply as luminance ratio; additive for near-black pixels to avoid division blow-up.
    if (l0 > 1e-4f) {
        p *= l / l0;
    } else {
        p += (l - l0);
    }
    return float4(toLinear(p), s.a);
}

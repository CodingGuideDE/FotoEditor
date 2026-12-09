#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Fade and grain (pipeline stage 12, over the cropped frame). Both work in perceptual units
// (gamma 2.2 over the linear working space) so their strength matches what the eye sees.
// Alpha rule (ARCHITECTURE.md §4.3): empty pixels stay empty, colour is edited unpremultiplied.

static float3 toPerceptual(float3 c) { return sign(c) * pow(abs(c), float3(1.0f / 2.2f)); }
static float3 toLinear(float3 p) { return sign(p) * pow(abs(p), float3(2.2f)); }

// Faded print: lifts the shadows (strongest at black) and lowers the whites a little.
// Monotonic for lift ≤ 0.3 and drop ≤ 0.2; HDR values above 1 are only shifted by `drop`.
extern "C" [[stitchable]] float4 fotoFade(coreimage::sample_t premultiplied, float lift, float drop)
{
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);
    float3 p = toPerceptual(s.rgb);
    float3 shadow = max(1.0f - p, 0.0f);
    float3 highlight = clamp(p, 0.0f, 1.0f);
    p += lift * shadow * shadow * shadow - drop * highlight * highlight * highlight * highlight;
    return coreimage::premultiply(float4(toLinear(p), s.a));
}

// Monochrome film grain: zero-mean noise from a fine and a coarse layer, strongest in the
// midtones and weaker in deep shadows and bright highlights (as on film).
extern "C" [[stitchable]] float4 fotoGrain(coreimage::sample_t premultiplied, coreimage::sample_t fine,
                                           coreimage::sample_t coarse, float fineGain, float coarseGain)
{
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);
    float3 p = toPerceptual(s.rgb);
    float luma = clamp(dot(p, float3(0.2126f, 0.7152f, 0.0722f)), 0.0f, 1.0f);
    float weight = 0.35f + 0.65f * 4.0f * luma * (1.0f - luma);
    float n = (fine.r - 0.5f) * fineGain + (coarse.r - 0.5f) * coarseGain;
    p += n * weight;
    return coreimage::premultiply(float4(toLinear(p), s.a));
}

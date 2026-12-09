#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Detail kernels (pipeline stage 11). Inputs are linear extended sRGB (ADR-007), premultiplied.

namespace fotoeditor {
    /// Relative luminance of linear sRGB (Rec. 709 weights).
    constant float3 kLuma = float3(0.2126f, 0.7152f, 0.0722f);
}

// Colour noise reduction: colour from a blurred copy, luminance from the original. Scaling the
// blurred colour to the original luminance removes coloured speckles without softening detail.
extern "C" [[stitchable]] float4 fotoChromaMerge(coreimage::sample_t original, coreimage::sample_t blurred)
{
    using namespace fotoeditor;
    if (original.a <= 0.0f) { return float4(0.0f); }
    if (blurred.a <= 0.0f) { return original; }
    float4 o = coreimage::unpremultiply(original);
    float4 b = coreimage::unpremultiply(blurred);
    float yo = dot(o.rgb, kLuma);
    float yb = dot(b.rgb, kLuma);
    float3 c = yb > 1e-5f ? b.rgb * (yo / yb) : o.rgb;
    return coreimage::premultiply(float4(c, o.a));
}

// Sharpening mask: keeps the sharpening only where it changes the luminance noticeably relative
// to the local brightness, i.e. on edges. Flat areas (skin, sky) and fine noise stay as they were.
// threshold 0 = no masking.
extern "C" [[stitchable]] float4 fotoSharpenMask(coreimage::sample_t original, coreimage::sample_t sharpened,
                                                 float threshold)
{
    using namespace fotoeditor;
    if (original.a <= 0.0f) { return float4(0.0f); }
    if (threshold <= 0.0f) { return sharpened; }
    float4 o = coreimage::unpremultiply(original);
    float4 s = coreimage::unpremultiply(sharpened);
    float yo = dot(o.rgb, kLuma);
    float change = abs(dot(s.rgb, kLuma) - yo) / (yo + 0.05f);
    float m = smoothstep(threshold * 0.5f, threshold, change);
    return coreimage::premultiply(float4(mix(o.rgb, s.rgb, m), o.a));
}

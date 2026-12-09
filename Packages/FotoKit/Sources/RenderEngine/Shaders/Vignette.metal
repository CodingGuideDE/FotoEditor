#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Vignette (pipeline stage 12, after the crop, so it always follows the visible frame).
//
// The distance d from the center is measured in a shape fitted to the frame: d = 1 on the
// shape's edge midpoints, √2 in the corners of an ellipse. roundness > 0 blends the axes towards
// a circle; roundness < 0 raises the superellipse exponent from 2 (ellipse) towards a rectangle.
// The vignette weight rises with smoothstep from `start` over `width`.
//
// amount < 0 darkens multiplicatively (keeps hue and works in linear light, like a lens);
// amount > 0 lightens towards white without touching HDR values above 1.

extern "C" [[stitchable]] float4 fotoVignette(coreimage::sample_t premultiplied, float2 center, float2 halfSize,
                                              float amount, float start, float width, float roundness,
                                              coreimage::destination dest)
{
    // Alpha rule (ARCHITECTURE.md §4.3): empty pixels stay empty, colour is edited unpremultiplied.
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);

    float2 axes = mix(halfSize, float2(min(halfSize.x, halfSize.y)), max(roundness, 0.0f));
    float2 q = abs((dest.coord() - center) / max(axes, float2(1.0f)));
    float n = 2.0f + max(-roundness, 0.0f) * 6.0f;
    float d = pow(pow(q.x, n) + pow(q.y, n), 1.0f / n);
    float w = smoothstep(start, start + max(width, 1e-3f), d);

    float3 c = s.rgb;
    if (amount < 0.0f) {
        c *= 1.0f + amount * w;
    } else {
        c += max(1.0f - c, 0.0f) * amount * w;
    }
    return coreimage::premultiply(float4(c, s.a));
}

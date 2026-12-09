#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// Clipping overlay on the canvas (shortcut J), same rule as `Histogram`:
// highlights = the brightest channel reaches white, shadows = all channels black.
// Thresholds and colors come from `ClippingOverlay` in linear working-space values.

extern "C" [[stitchable]] float4 fotoClipping(coreimage::sample_t premultiplied, float highlightThreshold,
                                              float shadowThreshold, float4 highlightColor, float4 shadowColor)
{
    // Alpha rule (ARCHITECTURE.md §4.3): empty pixels stay empty, colour is tested unpremultiplied.
    if (premultiplied.a <= 0.0f) { return premultiplied; }
    float4 s = coreimage::unpremultiply(premultiplied);
    float brightest = max(s.r, max(s.g, s.b));
    if (brightest >= highlightThreshold) {
        return coreimage::premultiply(float4(highlightColor.rgb, s.a));
    }
    if (brightest <= shadowThreshold) {
        return coreimage::premultiply(float4(shadowColor.rgb, s.a));
    }
    return premultiplied;
}

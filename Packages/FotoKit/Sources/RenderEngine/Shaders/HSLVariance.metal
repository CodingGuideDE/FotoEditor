#include <metal_stdlib>
#include <CoreImage/CoreImage.h>

using namespace metal;

// HSL variance: colour contrast within one colour (stage 6, after `fotoHSL`).
//
// Compares each pixel with its neighbourhood (`mean`, a blurred copy) in OKLab and scales the
// difference: variance > 0 makes neighbouring pixels of that colour differ more in hue,
// saturation and (half as much) lightness; < 0 pulls them towards their neighbourhood, so the
// colour becomes more uniform (e.g. blotchy skin). At −100 the colour takes on its local mean.
//
// How much a pixel takes part is decided by its own hue, with the same band centres and
// cosine weights as `fotoHSL`, plus the picked colour ranges. Where the neighbourhood is a
// clearly different colour (an edge between a red flower and a blue sky), the effect fades out,
// so no colour halos appear along edges. The result stays inside the RGB gamut of the input.

namespace fotoeditor_variance {
    constant float kBandCentres[8] = {
        0.5096f, 0.9215f, 1.9164f, 2.4871f, 3.3999f, 4.6094f, 5.1278f, 5.7317f,
    };
    constant float kTwoPi = 6.2831853f;
    constant float kGreyChroma = 0.04f;
    /// OKLab distance to the neighbourhood from which a pixel counts as an edge (no effect).
    constant float kEdgeStart = 0.03f;
    constant float kEdgeEnd = 0.07f;
    /// Lightness takes part with half the strength of hue and saturation.
    constant float kLightnessShare = 0.5f;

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

    /// Weight of a picked colour range at a pixel (same ellipsoid as in `fotoHSL`) times its variance.
    inline float rangeVariance(float l, float chroma, float hue, float4 centre, float2 widths, float variance) {
        if (variance == 0.0f) { return 0.0f; }
        float dh = 0.0f;
        if (centre.w > 0.0f) {
            float delta = hue - centre.z;
            delta -= kTwoPi * floor((delta + M_PI_F) / kTwoPi);
            dh = delta / centre.w;
        }
        float dc = (chroma - centre.y) / widths.x;
        float dl = (l - centre.x) / widths.y;
        float weight = 1.0f - smoothstep(0.0f, 1.0f, sqrt(dh * dh + dc * dc + dl * dl));
        if (centre.w > 0.0f) { weight *= smoothstep(0.0f, kGreyChroma, chroma); }
        return weight * variance;
    }
}

extern "C" [[stitchable]] float4 fotoHSLVariance(coreimage::sampler image, coreimage::sampler mean,
                                                 float4 varianceLow, float4 varianceHigh,
                                                 float4 range0Centre, float2 range0Widths, float range0Variance,
                                                 float4 range1Centre, float2 range1Widths, float range1Variance,
                                                 float4 range2Centre, float2 range2Widths, float range2Variance,
                                                 float4 range3Centre, float2 range3Widths, float range3Variance,
                                                 coreimage::destination dest)
{
    using namespace fotoeditor_variance;
    float4 premultiplied = image.sample(image.transform(dest.coord()));
    // Alpha rule (ARCHITECTURE.md §4.3): empty pixels stay empty, colour is edited unpremultiplied.
    if (premultiplied.a <= 0.0f) { return float4(0.0f); }
    float4 s = coreimage::unpremultiply(premultiplied);
    float4 neighbourhood = mean.sample(mean.transform(dest.coord()));
    if (neighbourhood.a <= 0.0f) { return premultiplied; }
    float3 m = coreimage::unpremultiply(neighbourhood).rgb;

    float3 lab = linearSRGBToOklab(s.rgb);
    float3 meanLab = linearSRGBToOklab(m);
    float chroma = length(lab.yz);
    float hue = atan2(lab.z, lab.y);
    if (hue < 0.0f) { hue += kTwoPi; }
    float l = lab.x;

    // Band weights from the pixel's own hue, as in fotoHSL.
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
    float variance = ((1.0f - upperWeight) * bandValue(varianceLow, varianceHigh, lower)
                      + upperWeight * bandValue(varianceLow, varianceHigh, upper))
        * smoothstep(0.0f, kGreyChroma, chroma);
    variance += rangeVariance(l, chroma, hue, range0Centre, range0Widths, range0Variance);
    variance += rangeVariance(l, chroma, hue, range1Centre, range1Widths, range1Variance);
    variance += rangeVariance(l, chroma, hue, range2Centre, range2Widths, range2Variance);
    variance += rangeVariance(l, chroma, hue, range3Centre, range3Widths, range3Variance);
    variance = clamp(variance, -1.0f, 1.0f);

    // Edges to another colour don't take part.
    float3 difference = lab - meanLab;
    variance *= 1.0f - smoothstep(kEdgeStart, kEdgeEnd, length(difference));
    if (variance == 0.0f) { return premultiplied; }

    float3 scale = float3(1.0f + kLightnessShare * variance, 1.0f + variance, 1.0f + variance);
    float3 newLab = meanLab + difference * scale;
    float3 result = oklabToLinearSRGB(newLab);

    float lowerBound = min(0.0f, min(s.r, min(s.g, s.b)));
    float upperBound = max(1.0f, max(s.r, max(s.g, s.b)));
    if (!inGamut(result, lowerBound, upperBound)) {
        // Keep lightness and hue, give up chroma until the colour fits.
        float inside = 0.0f;
        float outside = 1.0f;
        for (int i = 0; i < 10; i++) {
            float mid = 0.5f * (inside + outside);
            if (inGamut(oklabToLinearSRGB(float3(newLab.x, newLab.yz * mid)), lowerBound, upperBound)) { inside = mid; } else { outside = mid; }
        }
        result = oklabToLinearSRGB(float3(newLab.x, newLab.yz * inside));
    }
    return coreimage::premultiply(float4(result, s.a));
}

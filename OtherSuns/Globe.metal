#include <metal_stdlib>
using namespace metal;

/// A planet as a ball: a flat map, longitude -180 at its left and north at its top, wrapped round and lit in three flat
/// tones. `prime`, `east`, `north` and `sun` are unit vectors on the screen's axes: x right, y up, z toward the viewer.
[[stitchable]] half4 globe(float2 position, float2 center, float radius, float pixel,
                           float3 prime, float3 east, float3 north, float3 sun, half4 glow, texture2d<half> map) {
    constexpr sampler flat(filter::linear, s_address::repeat, t_address::clamp_to_edge);
    // A small ball squeezes many points of the map into one pixel.
    int across = radius < 40 ? 4 : 2;
    half4 total = 0;
    for (int i = 0; i < across * across; i++) {
        float2 at = position + ((float2(i % across, i / across) + 0.5) / across - 0.5) * pixel;
        float2 p = (at - center) / radius;
        float off = dot(p, p);
        if (off >= 1) continue;
        float3 n = float3(p.x, -p.y, sqrt(1 - off));
        float2 uv = float2(atan2(dot(n, east), dot(n, prime)) / (2 * M_PI_F) + 0.5, acos(clamp(dot(n, north), -1.0, 1.0)) / M_PI_F);
        half3 color = map.sample(flat, uv, level(0)).rgb;
        float light = dot(n, sun);
        color *= light > 0.3 ? half3(1) : light > 0 ? half3(0.68, 0.64, 0.76) : half3(0.24, 0.21, 0.36);
        color = mix(color, glow.rgb, half(0.6 * pow(1 - n.z, 2.5) * (light > 0 ? 1 : 0.35)));
        total += half4(color, 1);
    }
    return total / half(across * across);
}

// Suggested Metal sampling, before exposure and display mapping.
// d is the normalized camera ray, h the XZ direction toward the sun.
// Keep the signed sine of solar altitude. Do not use a clamped shadow elevation.
float4 clearSkySample(texture3d<half,access::sample> lut, float3 d, float2 h, float sinAltitude) {
    constexpr sampler linearClamp(coord::normalized, address::clamp_to_edge, filter::linear);
    const float invPi = 0.31830988618f;
    float scale = max(dot(d.xz, d.xz)*dot(h,h), 1.0e-10f);
    float bearing = acos(clamp(dot(d.xz,h)*rsqrt(scale),-1.0f,1.0f))*invPi;
    float elevation = 2.0f*asin(saturate(d.y))*invPi;
    float angle = asin(clamp(sinAltitude,-1.0f,1.0f))*invPi;
    bool below = angle < 0.0f;
    float f = saturate(abs(angle)*(below ? 15.0f : 2.0f));
    float b = below ? 0.25f : 0.10f;
    float t = 2.0f*f/(b+sqrt(b*b + 4.0f*(1.0f-b)*f));
    float3 idx = float3(95.0f*sqrt(elevation),71.0f*sqrt(bearing),16.0f+(below ? -16.0f : 47.0f)*t);
    return float4(lut.sample(linearClamp,(idx+0.5f)/float3(96.0f,72.0f,64.0f)));
}
// Example for a linear background lacking another exposure curve.
// The shader may already perform exposure, so adapt this to the scene.
// 'a' holds a hemispheric signal for mild eye adaptation, not opacity.
float3 ambientPreview(float4 air) {
    float gain = 19.0f*min(6.0f, sqrt(0.019f/max(air.a,0.0004f)));
    float3 x = gain*air.rgb;
    return x/(1.0f+x);
}

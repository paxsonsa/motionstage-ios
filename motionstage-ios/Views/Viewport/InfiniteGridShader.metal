#include <metal_stdlib>
using namespace metal;

[[ stitchable ]]
half4 infiniteGrid(
    float2 position,
    float2 offset,
    float gridSpacing,
    float lineWidth,
    half4 lineColor,
    half4 backgroundColor
) {
    // Apply offset to position
    float2 pos = position + offset;
    
    // Calculate distance to nearest grid line in both axes
    float2 coord = pos / gridSpacing;
    float2 grid = abs(fract(coord - 0.5) - 0.5) * gridSpacing;
    
    // Find minimum distance to any grid line
    float minDist = min(grid.x, grid.y);
    
    // Anti-aliased line rendering
    float lineAlpha = 1.0 - smoothstep(lineWidth * 0.5 - 0.5, lineWidth * 0.5 + 0.5, minDist);
    
    // Mix between background and line color
    return mix(backgroundColor, lineColor, half(lineAlpha));
}

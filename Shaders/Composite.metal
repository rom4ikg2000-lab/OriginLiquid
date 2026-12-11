//
//  Composite.metal
//  Final fragment stage: aspect-fill mapping, mask gating, effect dispatch,
//  output tone handling.
//
//  Single pipeline, effect selected by u.misc.y. Keeping one pipeline state
//  means the editor can switch effects without recompiling anything.
//

#include <metal_stdlib>
using namespace metal;

fragment float4 ol_fragment(OLVertexOut in [[stage_in]],
                            constant OLUniforms &u [[buffer(0)]],
                            texture2d<float> wallpaper [[texture(0)]],
                            texture2d<float> maskTexture [[texture(1)]]) {
    const float2 uv = in.uv;

    // view UV -> image UV (aspect fill, zoom, pan)
    float2 imageUV = (u.uvTransform * float4(uv, 0.0f, 1.0f)).xy;

    const float2 texelSize = 1.0f / float2(max((float)wallpaper.get_width(), 1.0f),
                                           max((float)wallpaper.get_height(), 1.0f));

    float3 baseColor = ol_sampleWallpaper(wallpaper, imageUV, texelSize);

    // Mask is stored in *image* UV space so it stays glued to the photo when
    // the preview is resized or the crop changes.
    float mask = ol_sampleMask(maskTexture, imageUV, u.misc.z);
    mask = ol_maskEdge(mask, u.p2.x);

    const float intensity = u.p0.x;
    if (mask * intensity < 0.0015f) {
        // Outside the effect region nothing moves: no extra sampling cost.
        return float4(ol_finish(baseColor, in.position.xy, u.touch.w), 1.0f);
    }

    const int effect = (int)u.misc.y;
    float3 color = baseColor;

    switch (effect) {
        case 0:
            color = ol_liquid_glass_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
        case 1:
            color = ol_water_drop_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
        case 2:
            color = ol_water_ripple_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
        case 3:
            color = ol_jelly_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
        case 4:
            color = ol_elastic_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
        case 5:
            color = ol_soft_waves_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
        case 6:
            color = ol_motion_parallax_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
        default:
            color = ol_liquid_glass_apply(uv, imageUV, baseColor, mask, u, wallpaper, texelSize);
            break;
    }

    return float4(ol_finish(color, in.position.xy, u.touch.w), 1.0f);
}

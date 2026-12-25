// 「水波」翻页的画布：一个原生自绘节点，把两页的整页贴图铺到跟着波形走的网格上。
// 贴图用 PixelMap 着色器 + drawVertices 画，几千个顶点只在原生侧算，不必每帧在 ArkTS 里造一堆坐标对象。
// 全部在 UI 线程调用。

#include "ripple_turn.h"

#include <algorithm>
#include <cmath>
#include <map>
#include <memory>

#include <arkui/native_interface.h>
#include <arkui/native_node.h>
#include <arkui/native_node_napi.h>
#include <arkui/native_type.h>
#include <multimedia/image_framework/image/pixelmap_native.h>
#include <native_drawing/drawing_brush.h>
#include <native_drawing/drawing_canvas.h>
#include <native_drawing/drawing_pixel_map.h>
#include <native_drawing/drawing_rect.h>
#include <native_drawing/drawing_sampling_options.h>
#include <native_drawing/drawing_shader_effect.h>
#include <native_drawing/drawing_types.h>

#include "napi_util.h"
#include "ripple_mesh.h"

namespace reader_native {
namespace {

static_assert(sizeof(RipplePoint) == sizeof(OH_Drawing_Point2D), "RipplePoint must match OH_Drawing_Point2D");

ArkUI_NativeNodeAPI_1 *NodeApi()
{
    static ArkUI_NativeNodeAPI_1 *api = [] {
        ArkUI_NativeNodeAPI_1 *found = nullptr;
        OH_ArkUI_GetModuleInterface(ARKUI_NATIVE_NODE, ArkUI_NativeNodeAPI_1, found);
        return found;
    }();
    return api;
}

/** 一页的整页贴图，连同铺网格用的着色器。 */
class PageTexture {
public:
    ~PageTexture()
    {
        if (shader_) OH_Drawing_ShaderEffectDestroy(shader_);
        if (bitmap_) OH_Drawing_PixelMapDissolve(bitmap_);
        if (native_) OH_PixelmapNative_Destroy(&native_);
    }

    /** pageWidth、pageHeight 是页面在画布上的像素大小；贴图可以比它小，按比例拉伸。 */
    static std::unique_ptr<PageTexture> Create(napi_env env, napi_value value, float pageWidth, float pageHeight,
        OH_Drawing_SamplingOptions *sampling)
    {
        auto texture = std::make_unique<PageTexture>();
        if (OH_PixelmapNative_ConvertPixelmapNativeFromNapi(env, value, &texture->native_) != IMAGE_SUCCESS ||
            !texture->native_) {
            return nullptr;
        }
        OH_Pixelmap_ImageInfo *info = nullptr;
        if (OH_PixelmapImageInfo_Create(&info) != IMAGE_SUCCESS || !info) return nullptr;
        uint32_t width = 0;
        uint32_t height = 0;
        if (OH_PixelmapNative_GetImageInfo(texture->native_, info) == IMAGE_SUCCESS) {
            OH_PixelmapImageInfo_GetWidth(info, &width);
            OH_PixelmapImageInfo_GetHeight(info, &height);
        }
        OH_PixelmapImageInfo_Release(info);
        if (width == 0 || height == 0) return nullptr;
        texture->width_ = static_cast<float>(width);
        texture->height_ = static_cast<float>(height);
        texture->scaleX_ = texture->width_ / pageWidth;
        texture->scaleY_ = texture->height_ / pageHeight;
        texture->bitmap_ = OH_Drawing_PixelMapGetFromOhPixelMapNative(texture->native_);
        if (!texture->bitmap_) return nullptr;
        texture->shader_ = OH_Drawing_ShaderEffectCreatePixelMapShader(texture->bitmap_, CLAMP, CLAMP, sampling,
            nullptr);
        return texture->shader_ ? std::move(texture) : nullptr;
    }

    /** 整页平铺。 */
    void DrawFlat(OH_Drawing_Canvas *canvas, float pageWidth, float pageHeight,
        OH_Drawing_SamplingOptions *sampling) const
    {
        OH_Drawing_Rect *source = OH_Drawing_RectCreate(0, 0, width_, height_);
        OH_Drawing_Rect *target = OH_Drawing_RectCreate(0, 0, pageWidth, pageHeight);
        OH_Drawing_CanvasDrawPixelMapRect(canvas, bitmap_, source, target, sampling);
        OH_Drawing_RectDestroy(source);
        OH_Drawing_RectDestroy(target);
    }

    void DrawMesh(OH_Drawing_Canvas *canvas, OH_Drawing_Brush *brush, RippleMesh &mesh) const
    {
        if (mesh.indices.empty()) return;
        for (RipplePoint &point : mesh.sources) {
            point.x *= scaleX_;
            point.y *= scaleY_;
        }
        OH_Drawing_BrushSetShaderEffect(brush, shader_);
        Draw(canvas, brush, mesh);
        OH_Drawing_BrushSetShaderEffect(brush, nullptr);
    }

    static void Draw(OH_Drawing_Canvas *canvas, OH_Drawing_Brush *brush, const RippleMesh &mesh)
    {
        if (mesh.indices.empty()) return;
        OH_Drawing_CanvasAttachBrush(canvas, brush);
        OH_Drawing_CanvasDrawVertices(canvas, VERTEX_MODE_TRIANGLES, static_cast<int32_t>(mesh.positions.size()),
            reinterpret_cast<const OH_Drawing_Point2D *>(mesh.positions.data()),
            mesh.sources.empty() ? nullptr : reinterpret_cast<const OH_Drawing_Point2D *>(mesh.sources.data()),
            mesh.colors.data(), static_cast<int32_t>(mesh.indices.size()), mesh.indices.data(),
            BLEND_MODE_MODULATE);
        OH_Drawing_CanvasDetachBrush(canvas);
    }

private:
    OH_PixelmapNative *native_ = nullptr;
    OH_Drawing_PixelMap *bitmap_ = nullptr;
    OH_Drawing_ShaderEffect *shader_ = nullptr;
    float width_ = 0;
    float height_ = 0;
    float scaleX_ = 1;
    float scaleY_ = 1;
};

class RippleStage {
public:
    RippleStage() : sampling_(OH_Drawing_SamplingOptionsCreate(FILTER_MODE_LINEAR, MIPMAP_MODE_NONE)) {}

    ~RippleStage()
    {
        Unmount();
        old_.reset();
        new_.reset();
        if (sampling_) OH_Drawing_SamplingOptionsDestroy(sampling_);
    }

    RippleStage(const RippleStage &) = delete;
    RippleStage &operator=(const RippleStage &) = delete;

    bool Mount(ArkUI_NodeContentHandle content)
    {
        Unmount();
        ArkUI_NativeNodeAPI_1 *api = NodeApi();
        if (!api || !content) return false;
        node_ = api->createNode(ARKUI_NODE_CUSTOM);
        if (!node_) return false;
        ArkUI_NumberValue full[] = {{.f32 = 1.0f}};
        ArkUI_AttributeItem fullItem = {full, 1, nullptr, nullptr};
        api->setAttribute(node_, NODE_WIDTH_PERCENT, &fullItem);
        api->setAttribute(node_, NODE_HEIGHT_PERCENT, &fullItem);
        // 常驻全屏，触摸一律放给下面的页面。
        ArkUI_NumberValue none[] = {{.i32 = ARKUI_HIT_TEST_MODE_NONE}};
        ArkUI_AttributeItem noneItem = {none, 1, nullptr, nullptr};
        api->setAttribute(node_, NODE_HIT_TEST_BEHAVIOR, &noneItem);
        api->addNodeCustomEventReceiver(node_, OnCustomEvent);
        api->registerNodeCustomEvent(node_, ARKUI_NODE_CUSTOM_EVENT_ON_DRAW, 0, this);
        if (OH_ArkUI_NodeContent_AddNode(content, node_) != 0) {
            Unmount();
            return false;
        }
        content_ = content;
        return true;
    }

    void Unmount()
    {
        ArkUI_NativeNodeAPI_1 *api = NodeApi();
        if (!node_ || !api) return;
        api->unregisterNodeCustomEvent(node_, ARKUI_NODE_CUSTOM_EVENT_ON_DRAW);
        api->removeNodeCustomEventReceiver(node_, OnCustomEvent);
        if (content_) OH_ArkUI_NodeContent_RemoveNode(content_, node_);
        api->disposeNode(node_);
        node_ = nullptr;
        content_ = nullptr;
    }

    bool SetPages(napi_env env, napi_value oldPage, napi_value newPage, float width, float height, float density,
        bool dark)
    {
        Clear();
        if (width < 1 || height < 1 || density <= 0) return false;
        auto before = PageTexture::Create(env, oldPage, width, height, sampling_);
        auto after = PageTexture::Create(env, newPage, width, height, sampling_);
        if (!before || !after) return false;
        old_ = std::move(before);
        new_ = std::move(after);
        wave_ = RippleWave();
        wave_.width = width;
        wave_.height = height;
        wave_.density = density;
        wave_.dark = dark;
        return true;
    }

    void Show(float originX, float originY, float radius, float strength)
    {
        if (!old_ || !new_) return;
        wave_.originX = originX;
        wave_.originY = originY;
        wave_.radius = radius;
        wave_.strength = strength;
        shown_ = true;
        Invalidate();
    }

    void Clear()
    {
        const bool had = shown_;
        shown_ = false;
        old_.reset();
        new_.reset();
        if (had) Invalidate();
    }

private:
    static void OnCustomEvent(ArkUI_NodeCustomEvent *event)
    {
        if (!event || OH_ArkUI_NodeCustomEvent_GetEventType(event) != ARKUI_NODE_CUSTOM_EVENT_ON_DRAW) return;
        auto *stage = static_cast<RippleStage *>(OH_ArkUI_NodeCustomEvent_GetUserData(event));
        ArkUI_DrawContext *context = OH_ArkUI_NodeCustomEvent_GetDrawContextInDraw(event);
        if (!stage || !context) return;
        auto *canvas = static_cast<OH_Drawing_Canvas *>(OH_ArkUI_DrawContext_GetCanvas(context));
        if (canvas) stage->Paint(canvas);
    }

    void Invalidate()
    {
        if (node_ && NodeApi()) NodeApi()->markDirty(node_, NODE_NEED_RENDER);
    }

    void Paint(OH_Drawing_Canvas *canvas)
    {
        if (!shown_ || !old_ || !new_) return;
        const RippleMeshBuilder builder(wave_);
        OH_Drawing_CanvasSave(canvas);
        OH_Drawing_Rect *page = OH_Drawing_RectCreate(0, 0, wave_.width, wave_.height);
        OH_Drawing_CanvasClipRect(canvas, page, INTERSECT, false);
        OH_Drawing_RectDestroy(page);
        const PageTexture *base = builder.Covered() ? new_.get() : old_.get();
        base->DrawFlat(canvas, wave_.width, wave_.height, sampling_);
        OH_Drawing_Brush *brush = OH_Drawing_BrushCreate();
        OH_Drawing_BrushSetAntiAlias(brush, false);
        OH_Drawing_BrushSetColor(brush, 0xFFFFFFFF);
        builder.BuildOld(mesh_);
        old_->DrawMesh(canvas, brush, mesh_);
        builder.BuildNew(mesh_);
        new_->DrawMesh(canvas, brush, mesh_);
        builder.BuildLight(mesh_);
        PageTexture::Draw(canvas, brush, mesh_);
        OH_Drawing_BrushDestroy(brush);
        OH_Drawing_CanvasRestore(canvas);
    }

    ArkUI_NodeHandle node_ = nullptr;
    ArkUI_NodeContentHandle content_ = nullptr;
    OH_Drawing_SamplingOptions *sampling_ = nullptr;
    std::unique_ptr<PageTexture> old_;
    std::unique_ptr<PageTexture> new_;
    RippleWave wave_;
    RippleMesh mesh_;
    bool shown_ = false;
};

std::map<int32_t, std::unique_ptr<RippleStage>> g_stages;
int32_t g_nextStage = 1;

/** 读出参数；第一个总是 rippleCreate 给的编号，画布已经销毁时返回空。 */
RippleStage *ReadStage(napi_env env, napi_callback_info info, size_t expected, napi_value *args)
{
    size_t argc = expected;
    int32_t id = 0;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < expected ||
        napi_get_value_int32(env, args[0], &id) != napi_ok) {
        ThrowError(env, "ripple: bad arguments");
        return nullptr;
    }
    const auto found = g_stages.find(id);
    return found == g_stages.end() ? nullptr : found->second.get();
}

float ReadFloat(napi_env env, napi_value value)
{
    double number = 0;
    if (napi_get_value_double(env, value, &number) != napi_ok || !std::isfinite(number)) return 0;
    return static_cast<float>(number);
}

napi_value MakeBool(napi_env env, bool value)
{
    napi_value result = nullptr;
    napi_get_boolean(env, value, &result);
    return result;
}

napi_value RippleCreate(napi_env env, napi_callback_info)
{
    const int32_t id = g_nextStage++;
    g_stages[id] = std::make_unique<RippleStage>();
    napi_value result = nullptr;
    napi_create_int32(env, id, &result);
    return result;
}

napi_value RippleMount(napi_env env, napi_callback_info info)
{
    napi_value args[2] = {nullptr, nullptr};
    RippleStage *stage = ReadStage(env, info, 2, args);
    ArkUI_NodeContentHandle content = nullptr;
    return MakeBool(env, stage && OH_ArkUI_GetNodeContentFromNapiValue(env, args[1], &content) == 0 &&
        stage->Mount(content));
}

napi_value RippleSetPages(napi_env env, napi_callback_info info)
{
    napi_value args[7] = {nullptr};
    RippleStage *stage = ReadStage(env, info, 7, args);
    if (!stage) return MakeBool(env, false);
    bool dark = false;
    napi_get_value_bool(env, args[6], &dark);
    return MakeBool(env, stage->SetPages(env, args[1], args[2], ReadFloat(env, args[3]), ReadFloat(env, args[4]),
        ReadFloat(env, args[5]), dark));
}

napi_value RippleShow(napi_env env, napi_callback_info info)
{
    napi_value args[5] = {nullptr};
    if (RippleStage *stage = ReadStage(env, info, 5, args)) {
        stage->Show(ReadFloat(env, args[1]), ReadFloat(env, args[2]), ReadFloat(env, args[3]),
            ReadFloat(env, args[4]));
    }
    return nullptr;
}

napi_value RippleClear(napi_env env, napi_callback_info info)
{
    napi_value args[1] = {nullptr};
    if (RippleStage *stage = ReadStage(env, info, 1, args)) stage->Clear();
    return nullptr;
}

napi_value RippleDispose(napi_env env, napi_callback_info info)
{
    napi_value args[1] = {nullptr};
    int32_t id = 0;
    if (ReadStage(env, info, 1, args) && napi_get_value_int32(env, args[0], &id) == napi_ok) g_stages.erase(id);
    return nullptr;
}

}  // namespace

napi_status DefineRippleTurn(napi_env env, napi_value exports)
{
    napi_property_descriptor descriptors[] = {
        {"rippleCreate", nullptr, RippleCreate, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rippleMount", nullptr, RippleMount, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rippleSetPages", nullptr, RippleSetPages, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rippleShow", nullptr, RippleShow, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rippleClear", nullptr, RippleClear, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"rippleDispose", nullptr, RippleDispose, nullptr, nullptr, nullptr, napi_default, nullptr},
    };
    return napi_define_properties(env, exports, sizeof(descriptors) / sizeof(descriptors[0]), descriptors);
}

}  // namespace reader_native

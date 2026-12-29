// Reads HEIC and HEIF photos with the decoder Windows provides, which needs the HEIF and HEVC
// extensions from the Microsoft Store. Both functions return -1 for a file that can't be read and
// -2 when an extension is missing.
#define WIN32_LEAN_AND_MEAN
#define COBJMACROS
#include <windows.h>
#include <objbase.h>
#include <wincodec.h>
#include <mferror.h>
#include <stdint.h>

typedef struct {
    IWICImagingFactory *factory;
    IWICStream *stream;
    IWICBitmapDecoder *decoder;
    IWICBitmapFrameDecode *frame;
    HRESULT init;
} Photo;

// Tells a damaged file from a PC that has no HEIF reader: both make WIC say "component not found".
static HRESULT explain(IWICImagingFactory *factory, HRESULT hr) {
    IWICBitmapDecoder *heif = NULL;
    if (hr != WINCODEC_ERR_COMPONENTNOTFOUND || !factory) return hr;
    if (FAILED(IWICImagingFactory_CreateDecoder(factory, &GUID_ContainerFormatHeif, NULL, &heif))) return hr;
    IWICBitmapDecoder_Release(heif);
    return WINCODEC_ERR_BADIMAGE;
}

static int64_t why(HRESULT hr) {
    return hr == WINCODEC_ERR_COMPONENTNOTFOUND || hr == WINCODEC_ERR_COMPONENTINITIALIZEFAILURE ||
                   hr == MF_E_TOPO_CODEC_NOT_FOUND || hr == REGDB_E_CLASSNOTREG
               ? -2
               : -1;
}

static HRESULT open_photo(Photo *p, const uint8_t *data, size_t len) {
    ZeroMemory(p, sizeof *p);
    p->init = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    if (len == 0 || len > 0x7fffffff) return E_INVALIDARG;
    HRESULT hr = CoCreateInstance(&CLSID_WICImagingFactory, NULL, CLSCTX_INPROC_SERVER, &IID_IWICImagingFactory, (void **)&p->factory);
    if (SUCCEEDED(hr)) hr = IWICImagingFactory_CreateStream(p->factory, &p->stream);
    // The stream only reads, whatever its parameter type says.
    if (SUCCEEDED(hr)) hr = IWICStream_InitializeFromMemory(p->stream, (BYTE *)(uintptr_t)data, (DWORD)len);
    if (SUCCEEDED(hr)) hr = IWICImagingFactory_CreateDecoderFromStream(p->factory, (IStream *)p->stream, NULL, WICDecodeMetadataCacheOnDemand, &p->decoder);
    hr = explain(p->factory, hr);
    if (SUCCEEDED(hr)) hr = IWICBitmapDecoder_GetFrame(p->decoder, 0, &p->frame);
    return hr;
}

static void close_photo(Photo *p) {
    if (p->frame) IWICBitmapFrameDecode_Release(p->frame);
    if (p->decoder) IWICBitmapDecoder_Release(p->decoder);
    if (p->stream) IWICStream_Release(p->stream);
    if (p->factory) IWICImagingFactory_Release(p->factory);
    if (SUCCEEDED(p->init)) CoUninitialize();
}

// The width in the high 32 bits and the height in the low ones.
int64_t photo_vault_heic_size(const uint8_t *data, size_t len) {
    Photo p;
    UINT w = 0, h = 0;
    HRESULT hr = open_photo(&p, data, len);
    if (SUCCEEDED(hr)) hr = IWICBitmapFrameDecode_GetSize(p.frame, &w, &h);
    close_photo(&p);
    if (FAILED(hr)) return why(hr);
    return w == 0 || h == 0 || w > 0xffff || h > 0xffff ? -1 : (int64_t)w << 32 | h;
}

// iPhones save Display P3 colours; this turns them into the sRGB the window expects.
static IWICBitmapSource *to_srgb(Photo *p) {
    IWICColorContext *from = NULL, *to = NULL;
    IWICColorTransform *change = NULL;
    IWICBitmapSource *out = NULL;
    UINT n = 0;
    if (SUCCEEDED(IWICImagingFactory_CreateColorContext(p->factory, &from)) &&
        SUCCEEDED(IWICImagingFactory_CreateColorContext(p->factory, &to)) &&
        SUCCEEDED(IWICColorContext_InitializeFromExifColorSpace(to, 1)) &&
        SUCCEEDED(IWICBitmapFrameDecode_GetColorContexts(p->frame, 1, &from, &n)) && n > 0 &&
        SUCCEEDED(IWICImagingFactory_CreateColorTransformer(p->factory, &change)) &&
        SUCCEEDED(IWICColorTransform_Initialize(change, (IWICBitmapSource *)p->frame, from, to, &GUID_WICPixelFormat32bppBGRA)))
        IWICColorTransform_QueryInterface(change, &IID_IWICBitmapSource, (void **)&out);
    if (change) IWICColorTransform_Release(change);
    if (from) IWICColorContext_Release(from);
    if (to) IWICColorContext_Release(to);
    return out;
}

// Fills `out` with RGBA rows. `cap` must be exactly width * height * 4. Returns 1.
int64_t photo_vault_heic_pixels(const uint8_t *data, size_t len, uint8_t *out, size_t cap) {
    Photo p;
    UINT w = 0, h = 0;
    IWICBitmapSource *picture = NULL;
    IWICFormatConverter *rgba = NULL;
    HRESULT hr = open_photo(&p, data, len);
    if (SUCCEEDED(hr)) hr = IWICBitmapFrameDecode_GetSize(p.frame, &w, &h);
    if (SUCCEEDED(hr) && ((uint64_t)w * h * 4 != cap || cap > 0x7fffffff)) hr = E_INVALIDARG;
    if (SUCCEEDED(hr)) {
        picture = to_srgb(&p);
        if (!picture) hr = IWICBitmapFrameDecode_QueryInterface(p.frame, &IID_IWICBitmapSource, (void **)&picture);
    }
    if (SUCCEEDED(hr)) hr = IWICImagingFactory_CreateFormatConverter(p.factory, &rgba);
    if (SUCCEEDED(hr)) hr = IWICFormatConverter_Initialize(rgba, picture, &GUID_WICPixelFormat32bppRGBA, WICBitmapDitherTypeNone, NULL, 0.0, WICBitmapPaletteTypeCustom);
    if (SUCCEEDED(hr)) hr = IWICFormatConverter_CopyPixels(rgba, NULL, w * 4, (UINT)cap, out);
    if (rgba) IWICFormatConverter_Release(rgba);
    if (picture) IWICBitmapSource_Release(picture);
    close_photo(&p);
    return SUCCEEDED(hr) ? 1 : why(hr);
}

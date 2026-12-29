// Native file dialogs for Photo Vault. Results are UTF-8, one path per line.
// Each function returns the number of bytes written, 0 if the user cancelled, or -1 on failure.
#define WIN32_LEAN_AND_MEAN
#define UNICODE
#define _UNICODE
#define COBJMACROS
#include <windows.h>
#include <objbase.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <stdint.h>
#include <string.h>

static int64_t append_path(IShellItem *item, uint8_t *out, size_t cap, size_t at) {
    PWSTR wide = NULL;
    if (FAILED(IShellItem_GetDisplayName(item, SIGDN_FILESYSPATH, &wide))) return -1;
    int need = WideCharToMultiByte(CP_UTF8, 0, wide, -1, NULL, 0, NULL, NULL);
    int64_t result = -1;
    if (need > 0 && at < cap && (size_t)need <= cap - at) {
        WideCharToMultiByte(CP_UTF8, 0, wide, -1, (char *)out + at, need, NULL, NULL);
        out[at + (size_t)need - 1u] = '\n'; // the terminator becomes the separator
        result = (int64_t)at + need;
    }
    CoTaskMemFree(wide);
    return result;
}

static int64_t finish(HRESULT shown) {
    return shown == HRESULT_FROM_WIN32(ERROR_CANCELLED) ? 0 : -1;
}

static int64_t pick_open(DWORD extra, const COMDLG_FILTERSPEC *types, UINT type_count,
                         const WCHAR *title, uint8_t *out, size_t cap) {
    HRESULT init = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    IFileOpenDialog *dialog = NULL;
    int64_t written = -1;
    if (SUCCEEDED(CoCreateInstance(&CLSID_FileOpenDialog, NULL, CLSCTX_INPROC_SERVER,
                                   &IID_IFileOpenDialog, (void **)&dialog))) {
        DWORD options = 0;
        IFileOpenDialog_GetOptions(dialog, &options);
        IFileOpenDialog_SetOptions(dialog, options | FOS_FORCEFILESYSTEM | FOS_NOCHANGEDIR | extra);
        IFileOpenDialog_SetTitle(dialog, title);
        if (type_count) IFileOpenDialog_SetFileTypes(dialog, type_count, types);
        HRESULT shown = IFileOpenDialog_Show(dialog, GetActiveWindow());
        IShellItemArray *items = NULL;
        if (FAILED(shown)) {
            written = finish(shown);
        } else if (SUCCEEDED(IFileOpenDialog_GetResults(dialog, &items))) {
            DWORD count = 0;
            IShellItemArray_GetCount(items, &count);
            written = 0;
            for (DWORD i = 0; i < count && written >= 0; i++) {
                IShellItem *item = NULL;
                if (FAILED(IShellItemArray_GetItemAt(items, i, &item))) { written = -1; break; }
                written = append_path(item, out, cap, (size_t)written);
                IShellItem_Release(item);
            }
            IShellItemArray_Release(items);
        }
        IFileOpenDialog_Release(dialog);
    }
    if (SUCCEEDED(init)) CoUninitialize();
    return written;
}

int64_t photo_vault_pick_photos(uint8_t *out, size_t cap) {
    static const COMDLG_FILTERSPEC types[] = {
        { L"Photos", L"*.jpg;*.jpeg;*.heic;*.heif;*.png;*.webp;*.gif;*.bmp;*.tif;*.tiff;*.tga;*.qoi" },
        { L"All files", L"*.*" },
    };
    return pick_open(FOS_ALLOWMULTISELECT | FOS_FILEMUSTEXIST, types, 2, L"Import photos", out, cap);
}

// Converts UTF-8 to a terminated wide string. Returns 0 if it doesn't fit.
static int widen(const uint8_t *text, size_t len, WCHAR *out, int cap) {
    int n = len == 0 || len > 65536 ? 0 : MultiByteToWideChar(CP_UTF8, 0, (const char *)text, (int)len, out, cap - 1);
    out[n] = 0;
    return n;
}

int64_t photo_vault_pick_folder(const uint8_t *title, size_t title_len, uint8_t *out, size_t cap) {
    WCHAR wide[256];
    widen(title, title_len, wide, 256);
    return pick_open(FOS_PICKFOLDERS, NULL, 0, wide, out, cap);
}

// Moves one file to the Recycle Bin. Returns 1 only if the file is gone afterwards. Where there's no
// Recycle Bin, such as a network drive, Windows asks before deleting for good.
int64_t photo_vault_recycle(const uint8_t *path, size_t len) {
    static WCHAR wide[32768];
    if (!widen(path, len, wide, 32768)) return 0;
    HRESULT init = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    IFileOperation *op = NULL;
    IShellItem *item = NULL;
    BOOL aborted = TRUE;
    if (SUCCEEDED(CoCreateInstance(&CLSID_FileOperation, NULL, CLSCTX_ALL, &IID_IFileOperation, (void **)&op))) {
        IFileOperation_SetOwnerWindow(op, GetActiveWindow());
        if (SUCCEEDED(IFileOperation_SetOperationFlags(op, FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_SILENT |
                                                           FOF_NOERRORUI | FOF_WANTNUKEWARNING | FOFX_RECYCLEONDELETE)) &&
            SUCCEEDED(SHCreateItemFromParsingName(wide, NULL, &IID_IShellItem, (void **)&item)) &&
            SUCCEEDED(IFileOperation_DeleteItem(op, item, NULL)) && SUCCEEDED(IFileOperation_PerformOperations(op)))
            IFileOperation_GetAnyOperationsAborted(op, &aborted);
        if (item) IShellItem_Release(item);
        IFileOperation_Release(op);
    }
    if (SUCCEEDED(init)) CoUninitialize();
    return !aborted && GetFileAttributesW(wide) == INVALID_FILE_ATTRIBUTES;
}

// There's no console, so problems before the window opens are shown in a message box.
void photo_vault_alert(const uint8_t *text, size_t len) {
    WCHAR wide[1024];
    int n = len > 1000 ? 0 : MultiByteToWideChar(CP_UTF8, 0, (const char *)text, (int)len, wide, 1023);
    wide[n] = 0;
    MessageBoxW(NULL, n ? wide : L"Photo Vault couldn't start.", L"Photo Vault", MB_OK | MB_ICONERROR);
}

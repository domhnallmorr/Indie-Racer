// Windows force output plus acquired-wheel input; Godot owns calibration.
// DirectInput constant-force design informed by gplaps/ICR2FFB (MIT).
// This is an independent implementation; no game memory access is needed.
#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#define DIRECTINPUT_VERSION 0x0800
#include <windows.h>
#include <dinput.h>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <new>

struct WheelInfo { GUID instance; GUID product; char name[512]; char guid[64]; };
struct Feedback {
    IDirectInput8W* input = nullptr;
    IDirectInputDevice8W* device = nullptr;
    IDirectInputEffect* effect = nullptr;
    HWND window = nullptr;
    WheelInfo wheels[64] = {};
    int count = 0;
    DWORD axis = DIJOFS_X;
    DWORD autocenter = 1;
    bool autocenter_saved = false;
    DWORD axis_offsets[8] = {};
    int axis_count = 0;
    DWORD button_offsets[128] = {};
    int button_count = 0;
    bool buffered = false;
    bool has_pov = false;
    char message[256] = "Ready; select a wheel and enable force feedback";
};

static bool fail(Feedback* f, const char* operation, HRESULT result) {
    std::snprintf(f->message, sizeof(f->message), "%s failed (0x%08lX)", operation,
                  static_cast<unsigned long>(result));
    return false;
}

static void close_device(Feedback* f) {
    if (!f) return;
    if (f->effect) { f->effect->Stop(); f->effect->Release(); f->effect = nullptr; }
    if (f->device) {
        f->device->SendForceFeedbackCommand(DISFFC_STOPALL);
        if (f->autocenter_saved) {
            DIPROPDWORD property = {};
            property.diph.dwSize = sizeof(property);
            property.diph.dwHeaderSize = sizeof(DIPROPHEADER);
            property.diph.dwHow = DIPH_DEVICE;
            property.dwData = f->autocenter;
            f->device->SetProperty(DIPROP_AUTOCENTER, &property.diph);
        }
        f->device->Unacquire();
        f->device->Release();
        f->device = nullptr;
    }
    f->window = nullptr;
    f->autocenter_saved = false;
}

static BOOL CALLBACK enumerate(const DIDEVICEINSTANCEW* device, void* context) {
    auto* f = static_cast<Feedback*>(context);
    if (f->count == 64) return DIENUM_STOP;
    auto& wheel = f->wheels[f->count++];
    wheel.instance = device->guidInstance;
    wheel.product = device->guidProduct;
    WideCharToMultiByte(CP_UTF8, 0, device->tszProductName, -1,
                        wheel.name, sizeof(wheel.name), nullptr, nullptr);
    const auto& g = wheel.instance;
    std::snprintf(wheel.guid, sizeof(wheel.guid),
        "%08lX-%04X-%04X-%02X%02X-%02X%02X%02X%02X%02X%02X",
        static_cast<unsigned long>(g.Data1), g.Data2, g.Data3,
        g.Data4[0], g.Data4[1], g.Data4[2], g.Data4[3],
        g.Data4[4], g.Data4[5], g.Data4[6], g.Data4[7]);
    return DIENUM_CONTINUE;
}

struct AxisChoice { DWORD offset = DIJOFS_X; bool found = false; };
// EnumObjects reports offsets in the driver's native format, not the format
// selected with SetDataFormat. G29's native X offset is 4, whereas DIJOFS_X is 0.
static bool axis_offset(const GUID& type, DWORD& offset) {
    if (IsEqualGUID(type, GUID_XAxis)) offset = DIJOFS_X;
    else if (IsEqualGUID(type, GUID_YAxis)) offset = DIJOFS_Y;
    else if (IsEqualGUID(type, GUID_ZAxis)) offset = DIJOFS_Z;
    else if (IsEqualGUID(type, GUID_RxAxis)) offset = DIJOFS_RX;
    else if (IsEqualGUID(type, GUID_RyAxis)) offset = DIJOFS_RY;
    else if (IsEqualGUID(type, GUID_RzAxis)) offset = DIJOFS_RZ;
    else return false;
    return true;
}
static BOOL CALLBACK choose_axis(const DIDEVICEOBJECTINSTANCEW* axis, void* context) {
    auto* choice = static_cast<AxisChoice*>(context);
    DWORD offset = 0;
    if ((axis->dwFlags & DIDOI_FFACTUATOR) && axis_offset(axis->guidType, offset)) {
        if (!choice->found || offset == DIJOFS_X) {
            choice->offset = offset;
            choice->found = true;
        }
        if (offset == DIJOFS_X) return DIENUM_STOP;
    }
    return DIENUM_CONTINUE;
}

static BOOL CALLBACK input_objects(const DIDEVICEOBJECTINSTANCEW* object, void* context) {
    auto* f = static_cast<Feedback*>(context);
    DWORD offset = 0;
    if ((object->dwType & DIDFT_AXIS) && f->axis_count < 8) {
        if (!axis_offset(object->guidType, offset)) {
            if (!IsEqualGUID(object->guidType, GUID_Slider)) return DIENUM_CONTINUE;
            int sliders = 0;
            for (int i = 0; i < f->axis_count; ++i) if (f->axis_offsets[i] >= DIJOFS_SLIDER(0)) ++sliders;
            if (sliders >= 2) return DIENUM_CONTINUE;
            offset = DIJOFS_SLIDER(sliders);
        }
        DIPROPRANGE range = {};
        range.diph.dwSize = sizeof(range);
        range.diph.dwHeaderSize = sizeof(DIPROPHEADER);
        range.diph.dwHow = DIPH_BYID;
        range.diph.dwObj = object->dwType;
        range.lMin = -32768;
        range.lMax = 32767;
        if (FAILED(f->device->SetProperty(DIPROP_RANGE, &range.diph))) return DIENUM_CONTINUE;
        DIPROPDWORD deadzone = {};
        deadzone.diph = range.diph;
        deadzone.diph.dwSize = sizeof(deadzone);
        deadzone.dwData = 0;
        if (FAILED(f->device->SetProperty(DIPROP_DEADZONE, &deadzone.diph))) return DIENUM_CONTINUE;
        f->axis_offsets[f->axis_count++] = offset;
    } else if ((object->dwType & DIDFT_BUTTON) && f->button_count < 128) {
        f->button_offsets[f->button_count] = DIJOFS_BUTTON(f->button_count);
        ++f->button_count;
    }
    return DIENUM_CONTINUE;
}

static void sort_offsets(DWORD* values, int count) {
    for (int i = 1; i < count; ++i) {
        DWORD value = values[i];
        int j = i;
        while (j > 0 && values[j-1] > value) { values[j] = values[j-1]; --j; }
        values[j] = value;
    }
}

extern "C" {
void* indy_ffb_create() { return new (std::nothrow) Feedback; }
void indy_ffb_destroy(void* context) {
    auto* f = static_cast<Feedback*>(context);
    if (!f) return;
    close_device(f);
    if (f->input) f->input->Release();
    delete f;
}
int indy_ffb_devices(void* context) {
    auto* f = static_cast<Feedback*>(context);
    if (!f) return 0;
    f->count = 0;
    if (!f->input) {
        HRESULT hr = DirectInput8Create(GetModuleHandleW(nullptr), DIRECTINPUT_VERSION,
            IID_IDirectInput8W, reinterpret_cast<void**>(&f->input), nullptr);
        if (FAILED(hr)) { fail(f, "DirectInput initialization", hr); return 0; }
    }
    HRESULT hr = f->input->EnumDevices(DI8DEVCLASS_GAMECTRL, enumerate, f,
                                      DIEDFL_ATTACHEDONLY | DIEDFL_FORCEFEEDBACK);
    if (FAILED(hr)) { fail(f, "Wheel enumeration", hr); return 0; }
    std::snprintf(f->message, sizeof(f->message), "%d force-feedback wheel(s) detected", f->count);
    return f->count;
}
const char* indy_ffb_name(void* context, int index) {
    auto* f = static_cast<Feedback*>(context);
    return f && index >= 0 && index < f->count ? f->wheels[index].name : "";
}
const char* indy_ffb_guid(void* context, int index) {
    auto* f = static_cast<Feedback*>(context);
    return f && index >= 0 && index < f->count ? f->wheels[index].guid : "";
}
int indy_ffb_vendor(void* context, int index) {
    auto* f = static_cast<Feedback*>(context);
    return f && index >= 0 && index < f->count ? LOWORD(f->wheels[index].product.Data1) : 0;
}
int indy_ffb_product(void* context, int index) {
    auto* f = static_cast<Feedback*>(context);
    return f && index >= 0 && index < f->count ? HIWORD(f->wheels[index].product.Data1) : 0;
}
const char* indy_ffb_status(void* context) {
    auto* f = static_cast<Feedback*>(context);
    return f ? f->message : "Could not allocate force-feedback backend";
}
void indy_ffb_close(void* context) { close_device(static_cast<Feedback*>(context)); }
bool indy_ffb_open(void* context, const char* guid, long long window) {
    auto* f = static_cast<Feedback*>(context);
    if (!f) return false;
    close_device(f);
    f->window = reinterpret_cast<HWND>(window);
    DWORD process = 0;
    GetWindowThreadProcessId(f->window, &process);
    if (!IsWindow(f->window) || process != GetCurrentProcessId() ||
        GetForegroundWindow() != GetAncestor(f->window, GA_ROOT)) {
        std::snprintf(f->message, sizeof(f->message), "Game window must have focus");
        return false;
    }
    // Enumeration is done by the setup screen. Reusing its instance GUID avoids
    // scanning every USB device when driving resumes or a connection fails.
    if (!f->input) {
        std::snprintf(f->message, sizeof(f->message), "Refresh wheels before opening force feedback");
        return false;
    }
    const WheelInfo* selected = nullptr;
    for (int i = 0; i < f->count; ++i)
        if (std::strcmp(guid, f->wheels[i].guid) == 0) selected = &f->wheels[i];
    if (!selected) {
        std::snprintf(f->message, sizeof(f->message), "Selected force-feedback wheel is disconnected");
        return false;
    }
    HRESULT hr = f->input->CreateDevice(selected->instance, &f->device, nullptr);
    if (FAILED(hr)) return fail(f, "Create wheel", hr);
    auto setup = [&](HRESULT result, const char* operation) {
        if (SUCCEEDED(result)) return true;
        fail(f, operation, result); close_device(f); return false;
    };
    if (!setup(f->device->SetDataFormat(&c_dfDIJoystick2), "Joystick format")) return false;
    if (!setup(f->device->SetCooperativeLevel(f->window, DISCL_EXCLUSIVE | DISCL_FOREGROUND),
               "Exclusive foreground access")) return false;
    // SDL also reads DirectInput wheels. Read the acquired device ourselves
    // while FFB is active so exclusive output cannot freeze controls. Match
    // SDL's compact, offset-sorted axis/button order and -32768..32767 range.
    f->axis_count = 0;
    f->button_count = 0;
    if (!setup(f->device->EnumObjects(input_objects, f, DIDFT_AXIS | DIDFT_BUTTON), "Map wheel inputs")) return false;
    DIDEVICEOBJECTINSTANCEW hat = {};
    hat.dwSize = sizeof(hat);
    f->has_pov = SUCCEEDED(f->device->GetObjectInfo(&hat, DIJOFS_POV(0), DIPH_BYOFFSET));
    // Rotary encoders can press and release between two physics samples.
    DIPROPDWORD buffer = {};
    buffer.diph = {sizeof(buffer), sizeof(buffer.diph), 0, DIPH_DEVICE};
    buffer.dwData = 128;
    f->buffered = SUCCEEDED(f->device->SetProperty(DIPROP_BUFFERSIZE, &buffer.diph));
    sort_offsets(f->axis_offsets, f->axis_count);
    sort_offsets(f->button_offsets, f->button_count);
    AxisChoice axis;
    if (!setup(f->device->EnumObjects(choose_axis, &axis, DIDFT_AXIS), "Find force axis")) return false;
    if (!axis.found) {
        std::snprintf(f->message, sizeof(f->message), "Wheel has no force-feedback steering axis");
        close_device(f); return false;
    }
    f->axis = axis.offset;
    DIPROPDWORD property = {};
    property.diph.dwSize = sizeof(property);
    property.diph.dwHeaderSize = sizeof(DIPROPHEADER);
    property.diph.dwHow = DIPH_DEVICE;
    if (SUCCEEDED(f->device->GetProperty(DIPROP_AUTOCENTER, &property.diph))) {
        f->autocenter = property.dwData;
        f->autocenter_saved = true;
    }
    property.dwData = FALSE;
    // Some drivers do not expose autocenter; a supported constant effect still works.
    f->device->SetProperty(DIPROP_AUTOCENTER, &property.diph);
    if (!setup(f->device->Acquire(), "Acquire wheel (close other FFB applications)")) return false;
    // Single-axis DirectInput effects require a zero direction; the signed
    // constant magnitude supplies left/right.
    LONG direction = 0;
    DICONSTANTFORCE force = { 0 };
    DIEFFECT effect = {};
    effect.dwSize = sizeof(effect);
    effect.dwFlags = DIEFF_CARTESIAN | DIEFF_OBJECTOFFSETS;
    // A stalled/crashed game cannot leave an infinite effect running.
    effect.dwDuration = 100 * 1000; // DirectInput uses microseconds.
    effect.dwGain = DI_FFNOMINALMAX;
    effect.dwTriggerButton = DIEB_NOTRIGGER;
    effect.cAxes = 1;
    effect.rgdwAxes = &f->axis;
    effect.rglDirection = &direction;
    effect.cbTypeSpecificParams = sizeof(force);
    effect.lpvTypeSpecificParams = &force;
    if (!setup(f->device->CreateEffect(GUID_ConstantForce, &effect, &f->effect, nullptr),
               "Create constant-force effect")) return false;
    std::snprintf(f->message, sizeof(f->message), "Active: %s", selected->name);
    return true;
}
bool indy_ffb_update(void* context, double magnitude) {
    auto* f = static_cast<Feedback*>(context);
    if (!f || !f->effect) return false;
    if (!std::isfinite(magnitude) || GetForegroundWindow() != GetAncestor(f->window, GA_ROOT)) {
        close_device(f);
        std::snprintf(f->message, sizeof(f->message), "Force released: focus lost or invalid sample");
        return false;
    }
    magnitude = magnitude < -1 ? -1 : (magnitude > 1 ? 1 : magnitude);
    DICONSTANTFORCE force = { static_cast<LONG>(magnitude * DI_FFNOMINALMAX) };
    DIEFFECT effect = {};
    effect.dwSize = sizeof(effect);
    effect.cbTypeSpecificParams = sizeof(force);
    effect.lpvTypeSpecificParams = &force;
    HRESULT hr = f->effect->SetParameters(&effect, DIEP_TYPESPECIFICPARAMS | DIEP_START);
    if (FAILED(hr)) {
        fail(f, "Update force (wheel lost or unavailable)", hr);
        close_device(f); return false;
    }
    return true;
}
bool indy_ffb_poll(void* context, float* axes, int* axis_count, unsigned char* buttons, int* button_count,
                   int* pov, unsigned char* events, int* event_count) {
    auto* f = static_cast<Feedback*>(context);
    if (!f || !f->device || !f->effect) return false;
    HRESULT hr = f->device->Poll();
    if (FAILED(hr)) {
        fail(f, "Poll wheel input", hr); close_device(f); return false;
    }
    *event_count = 0;
    if (f->buffered) {
        DIDEVICEOBJECTDATA data[128];
        DWORD count = 128;
        // On overflow discard incomplete history and use the live snapshot.
        if (f->device->GetDeviceData(sizeof(data[0]), data, &count, 0) == DI_OK) {
            for (DWORD i = 0; i < count; ++i) {
                DWORD index = data[i].dwOfs - DIJOFS_BUTTON(0);
                if (index < static_cast<DWORD>(f->button_count))
                    events[(*event_count)++] = static_cast<unsigned char>(index | (data[i].dwData & 0x80));
            }
        }
    }
    DIJOYSTATE2 state = {};
    hr = f->device->GetDeviceState(sizeof(state), &state);
    if (FAILED(hr)) {
        fail(f, "Read wheel input", hr); close_device(f); return false;
    }
    const auto* bytes = reinterpret_cast<const unsigned char*>(&state);
    *pov = f->has_pov && state.rgdwPOV[0] < 36000 ? static_cast<int>(state.rgdwPOV[0]) : -1;
    *axis_count = f->axis_count;
    *button_count = f->button_count;
    for (int i = 0; i < f->axis_count; ++i) {
        const LONG value = *reinterpret_cast<const LONG*>(bytes + f->axis_offsets[i]);
        axes[i] = (static_cast<float>(value) + 32768.0f) / 65535.0f * 2.0f - 1.0f;
    }
    for (int i = 0; i < f->button_count; ++i) buttons[i] = (bytes[f->button_offsets[i]] & 0x80) ? 1 : 0;
    return true;
}
}

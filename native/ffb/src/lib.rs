use godot::prelude::*;
use std::ffi::{CStr, CString, c_char, c_void};

struct ForceFeedbackExtension;
#[gdextension]
unsafe impl ExtensionLibrary for ForceFeedbackExtension {}

unsafe extern "C" {
    fn indy_ffb_create() -> *mut c_void;
    fn indy_ffb_destroy(context: *mut c_void);
    fn indy_ffb_devices(context: *mut c_void) -> i32;
    fn indy_ffb_name(context: *mut c_void, index: i32) -> *const c_char;
    fn indy_ffb_guid(context: *mut c_void, index: i32) -> *const c_char;
    fn indy_ffb_vendor(context: *mut c_void, index: i32) -> i32;
    fn indy_ffb_product(context: *mut c_void, index: i32) -> i32;
    fn indy_ffb_open(context: *mut c_void, guid: *const c_char, window: i64) -> bool;
    fn indy_ffb_update(context: *mut c_void, force: f64) -> bool;
    fn indy_ffb_close(context: *mut c_void);
    fn indy_ffb_status(context: *mut c_void) -> *const c_char;
    fn indy_ffb_poll(context: *mut c_void, axes: *mut f32, axis_count: *mut i32,
                     buttons: *mut u8, button_count: *mut i32, pov: *mut i32,
                     events: *mut u8, event_count: *mut i32) -> bool;
}

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct IndyForceFeedback {
    context: *mut c_void,
    base: Base<RefCounted>,
}

#[godot_api]
impl IRefCounted for IndyForceFeedback {
    fn init(base: Base<RefCounted>) -> Self {
        Self { context: unsafe { indy_ffb_create() }, base }
    }
}

impl Drop for IndyForceFeedback {
    fn drop(&mut self) {
        unsafe { indy_ffb_destroy(self.context) };
    }
}

fn string(pointer: *const c_char) -> GString {
    if pointer.is_null() { return GString::new(); }
    unsafe { CStr::from_ptr(pointer) }.to_string_lossy().as_ref().into()
}

#[godot_api]
impl IndyForceFeedback {
    /// Enumeration only: never acquires a wheel or creates a force effect.
    #[func]
    fn devices(&mut self) -> Array<VarDictionary> {
        let mut devices = Array::new();
        let count = unsafe { indy_ffb_devices(self.context) };
        for index in 0..count {
            let mut device = VarDictionary::new();
            device.set("name", &string(unsafe { indy_ffb_name(self.context, index) }));
            device.set("guid", &string(unsafe { indy_ffb_guid(self.context, index) }));
            device.set("vendor_id", unsafe { indy_ffb_vendor(self.context, index) });
            device.set("product_id", unsafe { indy_ffb_product(self.context, index) });
            devices.push(&device);
        }
        devices
    }

    #[func]
    fn open_device(&mut self, guid: GString, window: i64) -> bool {
        let Ok(guid) = CString::new(guid.to_string()) else { return false; };
        unsafe { indy_ffb_open(self.context, guid.as_ptr(), window) }
    }

    #[func]
    fn set_force(&mut self, force: f64) -> bool {
        unsafe { indy_ffb_update(self.context, force) }
    }

    #[func]
    fn close_device(&mut self) {
        unsafe { indy_ffb_close(self.context) };
    }

    #[func]
    fn input_state(&mut self) -> VarDictionary {
        let mut axes = [0.0f32; 8];
        let mut buttons = [0u8; 128];
        let mut events = [0u8; 128];
        let mut event_count = 0;
        let mut pov = -1;
        let mut axis_count = 0;
        let mut button_count = 0;
        let mut result = VarDictionary::new();
        if unsafe { indy_ffb_poll(self.context, axes.as_mut_ptr(), &mut axis_count,
                                 buttons.as_mut_ptr(), &mut button_count, &mut pov,
                                 events.as_mut_ptr(), &mut event_count) } {
            result.set("pov", pov);
            result.set("button_events", &PackedByteArray::from(&events[..event_count as usize]));
            result.set("axes", &PackedFloat32Array::from(&axes[..axis_count as usize]));
            result.set("buttons", &PackedByteArray::from(&buttons[..button_count as usize]));
        }
        result
    }

    #[func]
    fn status(&self) -> GString {
        string(unsafe { indy_ffb_status(self.context) })
    }
}

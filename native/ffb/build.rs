fn main() {
    let directory = std::env::var("INDY_FFB_LIB_DIR")
        .expect("Build with tools/build_force_feedback.ps1 (DirectInput bridge required)");
    println!("cargo:rustc-link-search=native={directory}");
    for library in ["indy_directinput", "dinput8", "dxguid", "user32"] {
        println!("cargo:rustc-link-lib={library}");
    }
    println!("cargo:rerun-if-env-changed=INDY_FFB_LIB_DIR");
    println!("cargo:rerun-if-changed=directinput.cpp");
}

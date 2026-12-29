# Source this script in PowerShell to configure the pinned Blood v0.0.26 + LLVM 23.1.7 toolchain:
#   . .\scripts\blood-env.ps1

$BloodBin = "C:\Users\vann\.blood-toolchain\v0.0.26\dist\bin"
$LlvmBin  = "C:\Users\vann\.blood-toolchain\llvm-23.1.7\dist\clang+llvm-23.1.7-x86_64-pc-windows-msvc\bin"
$WgpuDir  = "C:\Users\vann\.blood-toolchain\wgpu-native-v29.0.1.1\dist"

if (-not (Test-Path "$BloodBin\blood.exe")) {
    throw "Blood v0.0.26 not found at $BloodBin"
}
if (-not (Test-Path "$LlvmBin\clang.exe")) {
    throw "LLVM 23.1.7 clang.exe not found at $LlvmBin"
}

$env:BLOOD_CC      = "$LlvmBin\clang.exe"
$env:BLOOD_WASM_LD = "$LlvmBin\wasm-ld.exe"
$env:CBRX_WGPU_DIR = $WgpuDir
$env:PATH          = "$BloodBin;$LlvmBin;$env:PATH"

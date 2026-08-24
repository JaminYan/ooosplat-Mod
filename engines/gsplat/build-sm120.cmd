@echo off
setlocal
call "C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
set "DISTUTILS_USE_SDK=1"
set "PYTHONUTF8=1"
set "PYTHONIOENCODING=utf-8"
set "CUDA_HOME=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.2"
set "INCLUDE=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.2\include\cccl;%INCLUDE%"
set "TORCH_CUDA_ARCH_LIST=12.0"
set "MAX_JOBS=2"
rem Build only the modules required by the Gaussian-splat trainer on Windows.
set "BUILD_3DGS=1"
set "BUILD_ADAM=1"
set "BUILD_RELOC=1"
set "BUILD_EXPERIMENTAL=0"
cd /d "A:\project\splat\engines\gsplat\source"
"A:\project\splat\engines\gsplat\python\Scripts\python.exe" -m pip install . --no-build-isolation --force-reinstall --no-deps

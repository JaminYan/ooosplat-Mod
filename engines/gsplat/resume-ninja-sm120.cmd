@echo off
setlocal
call "C:\Program Files (x86)\Microsoft Visual Studio\18\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
set "CUDA_HOME=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.2"
set "PYTHONUTF8=1"
set "PYTHONIOENCODING=utf-8"
set "INCLUDE=C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v13.2\include\cccl;%INCLUDE%"
set "TORCH_CUDA_ARCH_LIST=12.0"
set "MAX_JOBS=1"
rem Keep the experimental Windows build focused on the 3D Gaussian trainer.
rem The 3D Gaussian-unwrapped module currently stalls CUDA 13.2 on sm_120.
set "BUILD_3DGS=1"
set "BUILD_ADAM=1"
set "BUILD_RELOC=1"
cd /d "A:\project\splat\engines\gsplat\source\build\temp.win-amd64-cpython-312\Release"
"A:\project\splat\engines\gsplat\python\Scripts\ninja.exe" -v -j 1
echo NinjaExit=%ERRORLEVEL%> "A:\project\splat\engines\gsplat\gsplat-ninja-final.status"

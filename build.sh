#!/bin/bash

set -e

KERNEL_DIR=$(pwd)

export ARCH=arm64
export LC_ALL=C
export USE_CCACHE=1

export KBUILD_BUILD_HOST="op-VirtualBox"
export KBUILD_BUILD_USER="premj01"

function prepare()
{
    echo "==== Checking Toolchain ===="

    command -v clang >/dev/null || {
        echo "clang missing"
        exit 1
    }

    command -v ld.lld >/dev/null || {
        echo "lld missing"
        exit 1
    }

    command -v llvm-ar >/dev/null || {
        echo "llvm-ar missing"
        exit 1
    }

    echo ""
    clang --version | head -1
    ld.lld --version | head -1

    echo ""
    echo "==== Checking GCC Android toolchain ===="

    if [ ! -d "los-4.9-64" ]; then
        git clone --depth=1 \
        https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_aarch64_aarch64-linux-android-4.9 \
        los-4.9-64
    fi

    if [ ! -d "los-4.9-32" ]; then
        git clone --depth=1 \
        https://github.com/LineageOS/android_prebuilts_gcc_linux-x86_arm_arm-linux-androideabi-4.9 \
        los-4.9-32
    fi

    echo ""
    echo "==== Cleaning old output ===="
    rm -rf out
    mkdir out
}

function build_kernel()
{
    echo ""
    echo "==== Generating Defconfig ===="
    make O=out ARCH=arm64 wasabi_defconfig

    echo ""
    echo "==== Starting Kernel Build ===="

    # Added LLVM_IAS=1 to enforce Clang internal assembly parsing
    PATH="${PATH}:${KERNEL_DIR}/los-4.9-64/bin:${KERNEL_DIR}/los-4.9-32/bin" \
    make \
        -j$(nproc --all) \
        O=out \
        ARCH=arm64 \
        CC="ccache clang" \
        LLVM=1 \
        LLVM_IAS=1 \
        CLANG_TRIPLE=aarch64-linux-gnu- \
        CROSS_COMPILE="${KERNEL_DIR}/los-4.9-64/bin/aarch64-linux-android-" \
        CROSS_COMPILE_ARM32="${KERNEL_DIR}/los-4.9-32/bin/arm-linux-androideabi-" \
        LD=ld.lld \
        AR=llvm-ar \
        NM=llvm-nm \
        OBJCOPY=llvm-objcopy \
        OBJDUMP=llvm-objdump \
        STRIP=llvm-strip \
        CONFIG_NO_ERROR_ON_MISMATCH=y

    echo ""
    echo "==== Build Finished ===="
    ls -lh out/arch/arm64/boot/
}

function package_kernel()
{
    echo ""
    echo "==== Packaging AnyKernel ===="
    rm -rf AnyKernel

    # Switched to the standard upstream AnyKernel3 repository to bypass missing branch errors
    git clone --depth=1 \
        https://github.com/osm0sis/AnyKernel3.git \
        AnyKernel

    # Safety Fix: Grabs Image.gz or Image.gz-dtb dynamically
    if [ -f "out/arch/arm64/boot/Image.gz-dtb" ]; then
        cp out/arch/arm64/boot/Image.gz-dtb AnyKernel/
    elif [ -f "out/arch/arm64/boot/Image.gz" ]; then
        cp out/arch/arm64/boot/Image.gz AnyKernel/
    else
        echo "Error: Kernel build image binaries not found!"
        exit 1
    fi

    cd AnyKernel

    # Configures the package template specifically for your Realme Wasabi
    sed -i 's/device.name1=/device.name1=wasabi/g' anykernel.sh
    sed -i 's/device.name2=/device.name2=RMX2001/g' anykernel.sh

    zip -r9 \
        Test-OSS-KERNEL-wasabi-custom.zip \
        *

    echo ""
    echo "Kernel ZIP created:"
    ls -lh *.zip
}

prepare
build_kernel
package_kernel

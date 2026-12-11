#!/usr/bin/bash

BIN_NAME=Force
SOURCE_PATH=src
DEBUG_FLAG="-debug -vet-unused-imports -vet-shadowing -vet-using-stmt -vet-using-param -vet-cast -warnings-as-errors -use-separate-modules"

[ -f "error.log" ] && rm "error.log"

# DEBUG MODE
export WGPU_ENABLE_VALIDATION=1
export RUST_BACKTRACE=full

odin build $SOURCE_PATH $DEBUG_FLAG -out:$BIN_NAME 2> error.log

if [ $? -ne 0 ]; then
    echo "Build failed."
    cat error.log
    sed -i 's/^||/  /' error.log
    exit 1
fi

./$BIN_NAME

exit 0

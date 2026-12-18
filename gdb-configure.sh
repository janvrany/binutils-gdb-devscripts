#!/bin/bash
#
set -e

GDB_SRC=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
GDB_BLD=$(pwd)

while getopts "h:s:b:" o; do
    case "${o}" in
    	h)
		;;
        s)
		GDB_SRC=${OPTARG}
		;;
        b)
        	GDB_BLD=${OPTARG}
        	;;
    esac
done
shift $((OPTIND-1))

test -d "${GDB_SRC}" || error "No such GDB source directory: ${GDB_SRC}"
test -f "${GDB_SRC}/gdb/MAINTAINERS" || error "Not a GDB source directory: ${GDB_SRC}"

: ${CC:="$(which ccache > /dev/null && echo 'ccache ')gcc"}
: ${CXX:="$(which ccache > /dev/null && echo 'ccache ')g++"}
: ${CFLAGS:="-fno-inline -g -O0 -fvar-tracking-assignments -fdiagnostics-color=always -fmax-errors=1 -fsanitize=address -Wno-error=calloc-transposed-args"}
: ${LD:="ld"}
: ${CXXFLAGS:="${CFLAGS} -fdiagnostics-all-candidates -D_GLIBCXX_DEBUG=1 -D_GLIBCXX_DEBUG_PEDANTIC=1 -D_GLIBCXX_SANITIZE_VECTOR=1"}
: ${LDFLAGS:="-fsanitize=address"}

case "$(uname -m)" in
	armv7l)
		# UBSAN causes GDB to crash, see PR/33841
		# https://sourceware.org/bugzilla/show_bug.cgi?id=33841
		enable_ubsan=''
		;;
	*)
		enable_ubsan='--enable-ubsan'
		;;
esac

# Use ldd or gold if available
if which ldd > /dev/null; then
    LD=ldd
    CFLAGS+=" -fuse-ld=lld"
    CXXFLAGS+=" -fuse-ld=lld"
elif which gold > /dev/null; then
    LD=gold
    LDFLAGS+=" --threads --thread-count,$(nproc)"
    CFLAGS+=" -fuse-ld=gold -Wl,--threads -Wl,--thread-count,$(nproc)"
    CXXFLAGS+=" -fuse-ld=gold -Wl,--threads -Wl,--thread-count,$(nproc)"
fi

src=$(realpath "${GDB_SRC}" --relative-to="${GDB_BLD}")
mkdir -p "${GDB_BLD}"

(cd "${GDB_BLD}" && \
	"${src}/configure"  \
		"CC=${CC}" "CXX=${CXX}" LD="${LD}" "CFLAGS=$CFLAGS" "CXXFLAGS=$CXXFLAGS" "LDFLAGS=$LDFLAGS" \
		"--prefix=$(mktemp -d)" \
		'--disable-binutils' \
		'--disable-gold' \
		'--disable-ld' \
		'--disable-sim' \
		'--disable-gprof' \
		'--disable-gprofng' \
		'--disable-gas' \
		'--disable-guile' \
		"--with-python=$(ls ${HOME}/Projects/gdb/cpython/build/install/bin/python3 2> /dev/null || command -v python3)" \
		'--with-debuginfod' \
		'--with-separate-debug-dir=/usr/lib/debug' \
		'--enable-silent-rules' \
		'--enable-werror' \
		'--enable-build-warnings' \
		'--enable-gdb-build-warnings' \
		'--enable-targets=all' \
		'--enable-unit-tests' \
		$enable_ubsan)

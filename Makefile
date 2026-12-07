# Builds the Rust core, generates Swift bindings and links the static library.
# Run `make` after changing anything in the incipit repository.

CORE ?= ../incipit
VERSION ?= 0.1.0

.PHONY: all bindings lib build clean

all: build

lib:
	cd $(CORE) && MACOSX_DEPLOYMENT_TARGET=14.0 cargo build -p incipit-ffi --release
	mkdir -p Vendor
	cp $(CORE)/target/release/libincipit_ffi.a Vendor/

bindings: lib
	cd $(CORE) && cargo run -q -p incipit-ffi --features bindgen-cli --bin uniffi-bindgen -- \
		generate --library target/release/libincipit_ffi.dylib --language swift \
		--out-dir ../incipit-macos/Sources/IncipitFFI
	mv Sources/IncipitFFI/incipit_ffiFFI.h Sources/IncipitFFI/incipit_ffiFFI.modulemap Sources/incipit_ffiFFI/

build: bindings
	swift build

clean:
	rm -rf .build Vendor/libincipit_ffi.a

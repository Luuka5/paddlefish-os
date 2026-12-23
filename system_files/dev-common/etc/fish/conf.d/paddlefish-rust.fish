# Point rustup at the system-wide toolchains baked into the image (writable by
# dev so rustup can install additional toolchains at runtime).
set -gx RUSTUP_HOME /usr/local/rustup

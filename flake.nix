{
  description = "zig problems: benchmarks and repros";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, rust-overlay }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ rust-overlay.overlays.default ];
      };

      zigBin = version: sha256:
        pkgs.stdenvNoCC.mkDerivation {
          pname = "zig-bin";
          inherit version;
          src = pkgs.fetchurl {
            url = "https://ziglang.org/download/${version}/zig-x86_64-linux-${version}.tar.xz";
            inherit sha256;
          };
          dontConfigure = true;
          dontBuild = true;
          dontFixup = true;
          installPhase = ''
            mkdir -p $out/lib/zig-${version} $out/bin
            cp -r ./* $out/lib/zig-${version}/
            ln -s $out/lib/zig-${version}/zig $out/bin/zig-${version}
          '';
        };

      zig17 = zigBin "0.17.1" "0ymix6kx49ka6lfpjxx9d1kajgg9x7kjqs7w1v70zzdw7hz8d09m";
      zig15 = zigBin "0.15.2" "0f9jz61fpjgc7bgfnl2hwm4ilgx68jn1s2wjnpjpd8ix307jgah2";

      rust = pkgs.rust-bin.stable."1.91.1".default;
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          zig17
          zig15
          rust
          pkgs.gcc
          pkgs.pkgsStatic.stdenv.cc
          pkgs.llvmPackages.llvm
          pkgs.binutils
          pkgs.python3
          pkgs.bc
          pkgs.time
          pkgs.fish
        ];
        shellHook = ''
          export ZIG_GLOBAL_CACHE_DIR=$PWD/.cache/zig-global
          export ZIG_LOCAL_CACHE_DIR=$PWD/.cache/zig-local
          export CARGO_TARGET_DIR=$PWD/.cache/cargo-target
        '';
      };
    };
}

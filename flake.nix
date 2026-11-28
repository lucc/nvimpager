{
  description = "Development flake for nvimpager";
  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixpkgs-unstable/nixexprs.tar.zst";
    flake-utils.url = "github:numtide/flake-utils";
    neovim.url = "github:nix-community/neovim-nightly-overlay";
  };

  outputs = { self, nixpkgs, flake-utils, neovim, ... }:
  let
    inherit (builtins) head match readFile;
    inherit (flake-utils.lib) eachDefaultSystem;
    inherit (nixpkgs.lib.strings) optionalString hasPrefix;
    inherit (nixpkgs.lib.sources) cleanSource cleanSourceWith;
    version = head (match ".*version=([0-9.]*)\n.*" (readFile ./nvimpager))
              + "-dev-${toString self.sourceInfo.lastModifiedDate}";
    src = cleanSourceWith {
      src = cleanSource self;
      filter = name: type: !hasPrefix ".git" (baseNameOf name)
                        && !hasPrefix "flake" (baseNameOf name);
    };
    nvimpager = {
      stdenv, neovim, ncurses, procps, scdoc, util-linux
    }:
    let
      unwrapped = neovim.unwrapped or neovim;
    in
    stdenv.mkDerivation {
      pname = "nvimpager";
      inherit src version;

      buildInputs = [
        ncurses # for tput
        procps # for nvim_get_proc() which uses ps(1)
      ];
      nativeBuildInputs = [ scdoc ];

      makeFlags = [ "PREFIX=$(out)" "VERSION=${version}" ];
      buildFlags = [ "nvimpager.configured" "nvimpager.1" ];
      preBuild = ''
      patchShebangs nvimpager
      substituteInPlace nvimpager --replace ':-nvim' ':-${neovim}/bin/nvim'
      '';

      doCheck = true;
      nativeCheckInputs = [ unwrapped.lua.pkgs.busted util-linux neovim ];
      # filter out one test that fails in the sandbox of nix
      preCheck = let
        neovim-new = null == match "^0\\.9\\..*" unwrapped.version;
        exclude-tags = "nix" + optionalString stdenv.hostPlatform.isDarwin ",mac"
                             + optionalString neovim-new ",v10";
      in ''
      checkFlagsArray+=('BUSTED=busted --output TAP --exclude-tags=${exclude-tags}')
       '';
    };
  in ({
    overlays.default = final: prev: {
      nvimpager = final.callPackage nvimpager {};
    };
  } // (eachDefaultSystem (system:
  let
    pkgs = import nixpkgs { inherit system; };
    callPackage = pkgs.callPackage nvimpager;
    neovim-nightly = neovim.packages.${system}.default;
    default = callPackage {};
    nightly = callPackage { neovim = neovim-nightly; };
    ldoc = pkgs.runCommandLocal "nvimpager-api-docs" {}
      "cd ${self} && ${pkgs.neovim.unwrapped.lua.pkgs.ldoc}/bin/ldoc . --dir $out";
  in {
    apps.default = flake-utils.lib.mkApp { drv = default; } // {
      meta.description = "use neovim as a pager";
    };
    packages = { inherit default nightly ldoc neovim-nightly; inherit (pkgs) neovim; };
    checks = { inherit default nightly ldoc; };
  })));
}

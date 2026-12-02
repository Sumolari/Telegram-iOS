{
  description = "Tools to build Telegram for iOS and publish it to an AltStore Classic source";

  # This flake is in custom/, and .envrc loads it as `path:./custom`, so that nix
  # copies only this directory to the store, not the whole repository.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [ "aarch64-darwin" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # The build needs Xcode, the network and the repository, so it cannot run in
      # the nix sandbox. Nix gives the tools; the commands do the work.
      mkTools =
        pkgs:
        let
          tool =
            name: runtimeInputs:
            pkgs.writeShellApplication {
              inherit name runtimeInputs;
              text = builtins.readFile ./scripts/common.sh + builtins.readFile ./scripts/${name}.sh;
            };
          tg-doctor = tool "tg-doctor" [ pkgs.jq ];
          tg-build = tool "tg-build" [
            pkgs.jq
            pkgs.openssl
            pkgs.python3 # Runs Make.py.
            pkgs.unzip
          ];
          tg-publish = tool "tg-publish" [
            pkgs.curl
            pkgs.imagemagick
            pkgs.jq
            pkgs.unzip
          ];
          tg-release = tool "tg-release" [
            tg-doctor
            tg-build
            tg-publish
          ];
        in
        {
          inherit
            tg-doctor
            tg-build
            tg-publish
            tg-release
            ;
        };
    in
    {
      packages = forAllSystems mkTools;

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = builtins.attrValues (mkTools pkgs);
          shellHook = ''
            echo "Telegram tools: tg-doctor, tg-build, tg-publish, tg-release (each has --help)"
          '';
        };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-rfc-style);
    };
}

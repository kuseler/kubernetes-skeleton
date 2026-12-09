{
  description = "Local k3d + FluxCD + PLTG observability GitOps devShell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            k3d
            go-task
            fluxcd
            kubectl
            kustomize
            kubernetes-helm
            yamllint
            kubeconform
            jq
            python3
          ];
        };
      });
    };
}

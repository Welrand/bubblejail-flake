{
  description = "Bubblewrap based sandboxing for desktop applications";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
  };

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      version = "0.10.4";

      pkgs = import nixpkgs { inherit system; };
      lxns = import ./lxns.nix { inherit pkgs python; };

      python = pkgs.python3;
      pythonWithPackages = python.withPackages (ps: [
        ps.jinja2
        ps.pyqt6
        ps.pyxdg
        ps.tomli-w
        ps.cattrs
        lxns
      ]);

      bubblejail = pkgs.stdenv.mkDerivation {
        pname = "bubblejail";
        version = version;

        meta = {
          description = "Bubblewrap based sandboxing for desktop applications";
          homepage = "https://github.com/igo95862/bubblejail";
          license = pkgs.lib.licenses.gpl3Plus;
          mainProgram = "bubblejail";
          platforms = pkgs.lib.platforms.linux;
        };

        src = pkgs.fetchFromGitHub {
          owner = "igo95862";
          repo = "bubblejail";
          tag = version;
          hash = "sha256-DJZF8TdUK9p7YSFLX2r2e/azMrk26bddPa5ggDKjGlQ=";
        };

        nativeBuildInputs = with pkgs; [
          meson
          ninja
          python.pkgs.jinja2
          pythonWithPackages
          qt6.wrapQtAppsHook
          makeWrapper
        ];

        buildInputs = with pkgs; [
          bubblewrap
          desktop-file-utils
          libnotify
          libseccomp.lib
          xdg-dbus-proxy
          qt6.qtbase
        ];

        preConfigure = ''
          substituteInPlace templates/bubblejail_launch_base.py.jinja \
            --replace-fail '#!/usr/bin/python3 -{{ PYTHON_SHEBANG_SHORT_OPTS }}' \
              '#!${python}/bin/python3'

          substituteInPlace src/bubblejail/services.py \
            --replace-fail 'yield ReadOnlyBind("/opt")' \
              'yield ReadOnlyBind("/opt")
                  yield ReadOnlyBind("/nix")'

          substituteInPlace src/bubblejail/bubblejail_seccomp.py \
            --replace-fail 'CDLL(find_library("seccomp"))' \
              'CDLL("${pkgs.libseccomp.lib}/lib/libseccomp.so.2")'

          substituteInPlace src/bubblejail/bubblejail_runner.py \
            --replace-fail 'bwrap_args = ["/usr/bin/bwrap"]' \
              'bwrap_args = ["${pkgs.bubblewrap}/bin/bwrap"]'
        '';

        postInstall = ''
          for executable in bubblejail bubblejail-config; do
            wrapProgram "$out/bin/$executable" \
              --prefix PATH : "${pkgs.xdg-dbus-proxy}/bin:${pkgs.bubblewrap}/bin:${pkgs.desktop-file-utils}/bin:${pkgs.libnotify}/bin" \
              --prefix PYTHONPATH : "$out/lib/bubblejail/python-packages:${pythonWithPackages}/${python.sitePackages}"
          done

          wrapProgram "$out/lib/bubblejail/bubblejail-helper" \
            --prefix PATH : "${pkgs.xdg-dbus-proxy}/bin:${pkgs.bubblewrap}/bin:${pkgs.desktop-file-utils}/bin:${pkgs.libnotify}/bin" \
            --prefix PYTHONPATH : "$out/lib/bubblejail/python-packages:${pythonWithPackages}/${python.sitePackages}"
        '';
      };
    in
    {
      packages.${system}.default = bubblejail;
      apps.${system}.bubblejail = {
        type = "app";
        program = "${bubblejail}/bin/bubblejail";
      };
    };
}

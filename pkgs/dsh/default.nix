{
  lib,
  bashInteractive,
  buildNpmPackage,
  fetchurl,
  jq,
  makeWrapper,
  nodejs,
  runCommand,
  versionCheckHook,
  versionCheckHomeHook ? null,
}:

let
  version = "0.3.0-rc.2";

  # The upstream npm tarball does not include a lockfile. Vendor the
  # production-only lockfile and hash both the source and dependency graph.
  source = fetchurl {
    url = "https://registry.npmjs.org/@deepseek-ai/dsh/-/dsh-${version}.tgz";
    hash = "sha256-6nYyzlDeVy1Vq9JMo0coegTRHIswJRQKPmUoHtK89Dk=";
  };

  srcWithLock = runCommand "dsh-source" { nativeBuildInputs = [ jq ]; } ''
    mkdir -p "$out"
    tar -xzf ${source} -C "$out" --strip-components=1

    jq 'del(.devDependencies)' "$out/package.json" > "$out/package.json.tmp"
    mv "$out/package.json.tmp" "$out/package.json"
    cp ${./package-lock.json} "$out/package-lock.json"
  '';
in
buildNpmPackage {
  pname = "dsh";
  inherit version;
  src = srcWithLock;

  npmDepsFetcherVersion = 2;
  npmDepsHash = "sha256-yV6XOluxPADwPAyXSORaP6HWpgi76L7m0nHlrogaF8g=";

  dontNpmBuild = true;
  nativeBuildInputs = [ makeWrapper ];

  postInstall = ''
    # /bin/bash does not exist on NixOS.
    substituteInPlace \
      $out/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-terminal-bash/lib/index.js \
      --replace-fail '"/bin/bash"' '"${lib.getExe bashInteractive}"'

    # The native addon cannot decode the Nixpkgs Node getter. Use the
    # supported Node internal module loader exposed by the wrapper instead.
    for f in index.js worker/profile-resolution-bootstrap.js; do
      substituteInPlace \
        $out/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-app-boot/lib/$f \
        --replace-fail 'createRequire(import.meta.url)("node-addon-require-builtin")' \
        '{ requireBuiltin: createRequire(import.meta.url) }'
    done

    # The inspector worker does not inherit the wrapper's --expose-internals.
    substituteInPlace \
      $out/lib/node_modules/@deepseek-ai/dsh/node_modules/@deepseek-ai/dsh-experimental-inspector/lib/index.js \
      --replace-fail 'execArgv: []' 'execArgv: ["--expose-internals"]'

    rm "$out/bin/dsh"
    makeWrapper ${lib.getExe nodejs} "$out/bin/dsh" \
      --argv0 dsh \
      --add-flags "--expose-internals" \
      --add-flags "$out/lib/node_modules/@deepseek-ai/dsh/lib/bin.js"
  '';

  doInstallCheck = true;
  # The home-profile hook is not available in every pinned Nixpkgs revision.
  nativeInstallCheckInputs = [ versionCheckHook ] ++ lib.optional (versionCheckHomeHook != null) versionCheckHomeHook;
  versionCheckProgramArg = "--version";

  meta = {
    description = "Open-source agent harness developed by DeepSeek AI";
    homepage = "https://github.com/deepseek-ai/deepseek-harness";
    downloadPage = "https://www.npmjs.com/package/@deepseek-ai/dsh";
    license = lib.licenses.mit;
    mainProgram = "dsh";
    platforms = lib.platforms.linux;
  };
}

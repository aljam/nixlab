# Build-only package for gwbtc/urbit-mcp. It produces the desk payload;
# deploying it into a live Urbit pier remains a deliberate manual step.
# Moved verbatim from flake.nix; only the argument plumbing changed.
{
  lib,
  stdenv,
  fetchzip,
  git,
  zig_0_15,
  src,
}:
let
  urbitMcpUrbitSrc = fetchzip {
    url = "https://github.com/urbit/urbit/archive/0f94550b941dfe046d9dff4a541330bd084e8cd1.tar.gz";
    hash = "sha256-VDEAwDPNB85aPved38aDoNJFqbhJcF7bh7+jFxFAEf4=";
  };

  urbitMcpTlonAppsSrc = fetchzip {
    url = "https://github.com/tloncorp/tlon-apps/archive/9f0c94771e4773567a2f55a727ffa31b0f6e8e9f.tar.gz";
    hash = "sha256-VhdQTrzBUp1/xk0AkAII3kHKifZ+kl+JbRoe06zoCh8=";
  };
in
stdenv.mkDerivation {
  pname = "urbit-mcp";
  version = "unstable-2026-12-09";

  inherit src;

  nativeBuildInputs = [
    git
    zig_0_15
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild
    export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-global-cache
    export ZIG_LOCAL_CACHE_DIR=$TMPDIR/zig-local-cache

    # build.zig looks for each import at
    # $ZIG_GLOBAL_CACHE_DIR/desk-deps/files/<sha256(url,commit,path)>
    # and only runs `git` when it is missing. Pre-seed every file from
    # the pinned Nix sources so no network access is needed.
    depFiles="$ZIG_GLOBAL_CACHE_DIR/desk-deps/files"
    mkdir -p "$depFiles"

    while read -r key path; do
      install -Dm644 "${urbitMcpUrbitSrc}/$path" "$depFiles/$key"
    done <<'EOF'
    e9fdd805594e17c42debddd5b30021d6287e461ea5ef9d37f4c7761dc4f04fe4 pkg/arvo/lib/pretty-file.hoon
    506e32853343cf82ef8b4aac0e7ac6a1e54df219fecb05f3af9c38981967a447 pkg/base-dev/lib/dbug.hoon
    954b9259020a8fba8e4829219052cb3e0c7e4c56cad23a6f9bdee19cbf5cab8f pkg/base-dev/lib/default-agent.hoon
    b475289ee3f2cb2e7c496ba1c96dcbb0b9fb078141cd7e89181a3b44be0cf73c pkg/base-dev/lib/server.hoon
    367e62ad033bf10bd1b2eb0b43a339f8baf9ded9fd5eda10f43a853d6dd24dfc pkg/base-dev/lib/skeleton.hoon
    8d2fc7f94899aaed77bf8888c67d7968c7df295ecda9bc019e035219c59db604 pkg/base-dev/lib/sole.hoon
    e97f644644a5429f97d89d6150636a2f36894c316a730a4a7bc075481a048fe5 pkg/base-dev/lib/strand.hoon
    ed40eccc413d7e4b08b0b68338313d77b347bc8c98bd593eadcdbc5cca358c73 pkg/base-dev/lib/strandio.hoon
    d6467e5aa7c88376e0849bc97c9cd0c9661a8e6f39cb435343a4d5bcc10bbefc pkg/base-dev/lib/test.hoon
    3a07f1bd812655df62123366710f92765aab189947610be8dbf6210d0b94003c pkg/base-dev/lib/verb.hoon
    2ba16ff7ad0c164a9d746990782dcb1eefe362f7e0422ecbe5a4a6a6f960f9e0 pkg/base-dev/mar/bill.hoon
    14d7a0ba98ea414ec5968be6e9b353521cb24dfc3234a5483a632085fc7e0abb pkg/base-dev/mar/hoon.hoon
    83174c2a2bdf3e2ffa6c2c3f108a34e73ae185a3c5dcd009bef236c944f86401 pkg/base-dev/mar/json.hoon
    2e6be828ebaa05e74efcc96c791ae44d9f94262a31ba9c6f5a5afe0588de6055 pkg/base-dev/mar/kelvin.hoon
    559c07e5f504c89c40d9a7402a59dfe08210c046ce27e0f45258d801ae06c1a6 pkg/base-dev/mar/mime.hoon
    53f64474c348bb57417b02b7eda47810c431ebfa0679b430ad0cf8e0194eb10c pkg/base-dev/mar/noun.hoon
    11e67d2fed4ffb771b912d58c832fb498e52d6bff321c9fce0157cbf1f2a45df pkg/base-dev/mar/ship.hoon
    1a19dac60d857a1d8c7804b837eb85d392b89f3427be1d54dc8fdd86521fe064 pkg/base-dev/mar/sole/action.hoon
    e84792f3c03529628d5e4b0263f1294994ef9d0612d5babe4195b78e381c3399 pkg/base-dev/mar/sole/effect.hoon
    d910deaaa54b7157862892ae35483f009eaa0420d431375eec8712a7f50d741c pkg/base-dev/mar/txt.hoon
    a0a433948c36733ff503ed6f66307028650ce984c8b35455ca1b067514aeaaac pkg/base-dev/sur/sole.hoon
    733d8f854ea030a0b6dab56ccd81822b9cab003f13ee3a3e74a14f0fc7f226a3 pkg/base-dev/sur/aquarium.hoon
    25b64196c3d99a389f907680d8bf5b10cbfb4455defcabd8a80f625cb07c1eee pkg/base-dev/sur/spider.hoon
    7e65d16b06088e9b3d2ee112e01b7a692d87f3222390790603469d1bcef7062a pkg/base-dev/sur/verb.hoon
    EOF

    install -Dm644 \
      "${urbitMcpTlonAppsSrc}/desk/lib/test-agent.hoon" \
      "$depFiles/ccfd72f4c2f35790777b1242afe056600c158c24cf7d542ee1894251178d7223"

    zig build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/urbit-mcp
    cp -r zig-out/. $out/share/urbit-mcp/
    runHook postInstall
  '';

  meta = with lib; {
    description = "General-purpose Model Context Protocol interface for Urbit";
    homepage = "https://github.com/gwbtc/urbit-mcp";
    license = licenses.mit;
    platforms = platforms.linux;
  };
}

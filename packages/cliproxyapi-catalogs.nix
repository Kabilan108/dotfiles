{
  fetchurl,
  jq,
  runCommand,
}:
let
  rev = "3f245b8d47159ba7f431b8fc5ac8fde85472e148";
  upstream =
    name: hash:
    fetchurl {
      url = "https://raw.githubusercontent.com/router-for-me/models/${rev}/${name}";
      inherit hash;
    };
  models = upstream "models.json" "sha256-6rvp9wj/QDi4/yYHZxvkqwc0BM9prdTREnvq7XMytmw=";
  codexClientModels = upstream "codex_client_models.json" "sha256-UIjdXtkAz3pCC6RlGvf3RxMNY4Cn/iM2X9GwLwrCyow=";
in
runCommand "cliproxyapi-catalogs" { nativeBuildInputs = [ jq ]; } ''
  mkdir -p $out

  jq '
    if [.[] | arrays | .[] | select(.id? == "gpt-6.3-astra")] != [] then
      error("upstream models.json lists gpt-6.3-astra; remove packages/cliproxyapi-catalogs.nix")
    else . end
    | with_entries(
        if (.key | startswith("codex-")) and any(.value[]; .id == "gpt-6.2-astra") then
          .value |= ([.[] | select(.id == "gpt-6.2-astra")
            | .id = "gpt-6.3-astra"
            | .display_name = "GPT 6.3 Astra"
            | .version = "gpt-6.3"
            | .description = "GPT-6.3 Astra is our most capable and intuitive model."
            | .created = 1796947200] + .)
        else . end)
  ' ${models} > $out/models.json

  jq --slurpfile astra ${./cliproxyapi-catalogs/gpt-6.3-astra.json} '
    if any(.models[]; .slug == "gpt-6.3-astra") then
      error("upstream codex_client_models.json lists gpt-6.3-astra; remove packages/cliproxyapi-catalogs.nix")
    else . end
    | ($astra[0] | with_entries(select(.value != null))) as $openai
    | .models |= ([.[] | select(.slug == "gpt-6.2-astra") | . + $openai] + .)
  ' ${codexClientModels} > $out/codex_client_models.json
''

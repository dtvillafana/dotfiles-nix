pins: name:
let
  model = pins.${name + "-gguf"};
  url = builtins.match "https://huggingface.co/([^/]+/[^/]+)/resolve/([^/]+)/(.+)" model.url;
  projector = pins.${name + "-mmproj"} or null;
in
{
  # Keep the existing modelOverrides fields usable for custom downloads.
  repo = builtins.elemAt url 0;
  revision = builtins.elemAt url 1;
  file = builtins.elemAt url 2;
  hash = model.sha256;
}
// (
  if projector == null then
    { }
  else
    assert builtins.dirOf projector.url == builtins.dirOf model.url;
    {
      projector = builtins.baseNameOf projector.url;
      projectorHash = projector.sha256;
    }
)

{
  python3,
  systemd,
  writeShellApplication,
}:
let
  python = python3.withPackages (ps: [ ps.mcp ]);
in
writeShellApplication {
  name = "protonmail-bridge-mcp";
  runtimeInputs = [
    python
    systemd
  ];
  text = ''
    exec python3 ${./mcp_email.py} "$@"
  '';
}

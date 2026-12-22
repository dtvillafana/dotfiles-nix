{ self, ... }:
{
  flake.nixosModules.desktopServices =
    { pkgs, ... }:
    {
      imports = [ self.nixosModules.peripheralDefaults ];

      # Keep Secret Service on the same pass store used from the terminal.
      services.passSecretService.enable = true;
      services.gnome.gnome-keyring.enable = false;
      # SSH keys already go through gpg-agent.
      services.gnome.gcr-ssh-agent.enable = false;
      # Avoid pinentry-gnome3 calling back into the pass-backed service.
      programs.gnupg.agent.settings.no-allow-external-cache = "";

      fonts.packages = with pkgs.nerd-fonts; [
        jetbrains-mono
        symbols-only
      ];
      networking.networkmanager.enable = true;
      services.printing.enable = true;
      hardware.bluetooth.enable = true;
      services.pulseaudio.enable = false;
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;
      };
      environment.systemPackages = [ pkgs.pavucontrol ];
    };
}

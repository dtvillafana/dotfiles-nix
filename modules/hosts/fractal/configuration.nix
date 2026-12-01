{
  flake.nixosModules.fractalConfig = {
    boot.loader.grub = {
      enable = true;
      device = "/dev/disk/by-id/nvme-eui.0025382941a0bba3";
      useOSProber = true;
    };

    # Keep the existing GNOME session available alongside vir's Hyprland session.
    services.displayManager.defaultSession = "hyprland-uwsm";
    services.displayManager.gdm.enable = true;
    services.desktopManager.gnome.enable = true;

    services.xserver.videoDrivers = [ "nvidia" ];
    # The GeForce GTX 1660 SUPER (Turing) supports NVIDIA's open kernel modules.
    hardware.nvidia = {
      open = true;
      modesetting.enable = true;
    };

    services.sheepit = {
      memoryGiB = 4;
      ignoredGpuUserServices = [
        "hex.service"
        "hokum.service"
      ];
    };
  };
}

{
  config,
  lib,
  pkgs,
  nodeName,
  ...
}:

{
  # Experimental features
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Use the systemd-boot EFI boot loader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.configurationLimit = 10;

  # Use latest kernel.
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Activates the Intel microcode update line in hardware-configuration.nix.
  hardware.enableRedistributableFirmware = true;

  networking.hostName = nodeName;

  # Networking is managed by systemd-networkd in ./network.nix.
  networking.networkmanager.enable = false;

  # Set your time zone.
  time.timeZone = "UTC";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.operator = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # Enable ‘sudo’ for the user.
    openssh.authorizedKeys.keys = import ../../lib/keys.nix;
  };

  # The operator account authenticates by key only
  security.sudo.wheelNeedsPassword = false;

  # Active fast fetch at login
  programs.bash = {
    loginShellInit = ''
      ${pkgs.fastfetch}/bin/fastfetch
    '';
  };

  # List packages installed in system profile.
  # Use https://search.nixos.org/ to search for packages (and options).
  environment.systemPackages = with pkgs; [
    dig
    fastfetch
    git
    htop
  ];

  # Enable the OpenSSH daemon.
  services.openssh.enable = true;
  services.openssh.settings.PasswordAuthentication = false;
  services.openssh.settings.PermitRootLogin = "no";
}

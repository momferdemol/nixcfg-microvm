# Edit this configuration file to define what should be installed on
# your system. Help is available in the configuration.nix(5) man page, on
# https://search.nixos.org/options and in the NixOS manual (`nixos-help`).

{ config, lib, pkgs, ... }:

{
  imports =
    [ # Include the results of the hardware scan.
      ./hardware-configuration.nix
    ];

  # Experimental features
  nix.settings.experimental-features = [
    "nix-command" "flakes"
  ];

  # Use the systemd-boot EFI boot loader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
  boot.loader.systemd-boot.configurationLimit = 10;

  # Use latest kernel.
  boot.kernelPackages = pkgs.linuxPackages_latest;

  # Activates the Intel microcode update line in hardware-configuration.nix.
  hardware.enableRedistributableFirmware = true;

  networking.hostName = "hp600";

  # Networking is managed by systemd-networkd in ./microvm.nix.
  networking.networkmanager.enable = false;

  # Set your time zone.
  time.timeZone = "UTC";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_US.UTF-8";

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.operator = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # Enable ‘sudo’ for the user.
    openssh.authorizedKeys.keys = [
      # Administrative key; only public material belongs in the repository.
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICXr+cQbVrhNqcxKyQ/txFwoURM2v57p8FlLqIlfhHi0 momfer.mol@pm.me"
    ];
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

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # networking.firewall.allowedUDPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;

  # Initial version, do not update
  system.stateVersion = "26.05";

}
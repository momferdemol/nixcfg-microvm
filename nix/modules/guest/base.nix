{
  lib,
  pkgs,
  ...
}:

{
  # Active fast fetch at login. Only run on interactive terminals so
  # non-interactive SSH commands such as git-upload-pack keep clean stdio.
  programs.bash = {
    loginShellInit = ''
      if [ -t 0 ] && [ -t 1 ]; then
        ${pkgs.fastfetch}/bin/fastfetch
      fi
    '';
  };

  # List packages installed in system profile.
  environment.systemPackages = with pkgs; [
    dig
    fastfetch
  ];

  # DNS queries are part of normal guest verification.
  networking.firewall.allowedTCPPorts = [ 22 ];

  # Key-only SSH for root. The host key lives on the persistent /var volume so
  # the guest keeps its identity across restarts.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
    hostKeys = [
      {
        path = "/var/lib/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
  };

  users.users.root.openssh.authorizedKeys.keys = import ../../lib/keys.nix;

  # Serial console autologin so the first foreground boot is inspectable even
  # without working networking.
  services.getty.autologinUser = "root";
}

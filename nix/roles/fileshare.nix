{
  config,
  lib,
  ...
}:

let
  cfg = config.roles.fileshare;

  # One availability and read-only policy for every consumer. extraOptions is
  # appended so a consumer can add to the policy but not replace it.
  mountOptions = [
    "nfsvers=4.1"
    "ro"
    "noatime"
    "nofail"
    "x-systemd.automount"
    "x-systemd.idle-timeout=300"
    "x-systemd.mount-timeout=15"
    "_netdev"
  ];

  mkFileSystem = mount: {
    name = mount.mountPoint;
    value = {
      device = "${mount.server}:${mount.export}";
      fsType = "nfs";
      options = mountOptions ++ mount.extraOptions;
    };
  };
in
{
  options.roles.fileshare = {
    enable = lib.mkEnableOption "LAN NFS share mounts";

    mounts = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            server = lib.mkOption {
              type = lib.types.str;
              example = "192.168.10.14";
              description = "Host name or address of the NFS server.";
            };

            export = lib.mkOption {
              type = lib.types.str;
              example = "/mnt/media/video";
              description = "Path exported by the server.";
            };

            mountPoint = lib.mkOption {
              type = lib.types.str;
              example = "/mnt/video";
              description = "Absolute path where the export is mounted.";
            };

            extraOptions = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Extra mount options appended to the role's policy.";
            };
          };
        }
      );
      default = [ ];
      description = "Read-only NFS exports to mount on demand.";
    };
  };

  config = lib.mkIf cfg.enable {
    fileSystems = lib.listToAttrs (map mkFileSystem cfg.mounts);
  };
}

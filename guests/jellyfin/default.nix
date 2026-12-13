{
  config,
  lib,
  pkgs,
  site,
  ...
}:

let
  # The NixOS Jellyfin module only writes encoding.xml when hardware
  # acceleration is enabled, so a software-only guest would keep Jellyfin's
  # defaults. Install the declarative file before every start instead.
  encodingXml = pkgs.writeText "jellyfin-encoding.xml" ''
    <?xml version="1.0" encoding="utf-8"?>
    <EncodingOptions xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
      <EncodingThreadCount>4</EncodingThreadCount>
      <EnableThrottling>true</EnableThrottling>
      <ThrottleDelaySeconds>180</ThrottleDelaySeconds>
      <EnableSegmentDeletion>true</EnableSegmentDeletion>
      <SegmentKeepSeconds>720</SegmentKeepSeconds>
      <HardwareAccelerationType>none</HardwareAccelerationType>
      <EnableTonemapping>true</EnableTonemapping>
      <H264Crf>23</H264Crf>
      <H265Crf>28</H265Crf>
      <EncoderPreset>veryfast</EncoderPreset>
      <EnableHardwareEncoding>false</EnableHardwareEncoding>
      <AllowHevcEncoding>false</AllowHevcEncoding>
      <AllowAv1Encoding>false</AllowAv1Encoding>
      <EnableIntelLowPowerH264HwEncoder>false</EnableIntelLowPowerH264HwEncoder>
      <EnableIntelLowPowerHevcHwEncoder>false</EnableIntelLowPowerHevcHwEncoder>
      <EnableSubtitleExtraction>true</EnableSubtitleExtraction>
      <HardwareDecodingCodecs />
    </EncodingOptions>
  '';
in
{
  imports = [
    ../../modules/guest
    ../../roles/fileshare.nix
  ];

  microvm = {
    hypervisor = "qemu";
    vcpu = 4;
    mem = 4096;
    volumes = [
      {
        mountPoint = "/var";
        image = "var.img";
        size = 65536; # MiB (64 GiB)
      }
    ];
  };

  roles.fileshare = {
    enable = true;
    mounts = [
      {
        server = site.nas;
        export = site.shares.video;
        mountPoint = "/mnt/video";
      }
    ];
  };

  # The NAS maps every NFS client to its read-only media_reader identity, so
  # Jellyfin keeps its default service user instead of matching a NAS uid/gid.
  services.jellyfin = {
    enable = true;
    hardwareAcceleration.enable = false;
    forceEncodingConfig = true;
    transcoding = {
      threadCount = 4;
      encodingPreset = "veryfast";
      throttleTranscoding = true;
      deleteSegments = true;
    };
  };

  # Jellyfin 12.4 has no concurrent-transcode setting; install the supported
  # software-transcoding values declaratively.
  systemd.services.jellyfin.serviceConfig.ExecStartPre = lib.mkAfter [
    "${pkgs.writeShellScript "jellyfin-encoding-config" ''
      ${pkgs.coreutils}/bin/install -m 0600 ${encodingXml} ${config.services.jellyfin.configDir}/encoding.xml
    ''}"
  ];

  # The baseline already opens TCP 22; add only the Jellyfin HTTP port.
  networking.firewall.allowedTCPPorts = [ 8096 ];

  system.stateVersion = "26.11";
}

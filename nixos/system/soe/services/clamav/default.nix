{
  config,
  pkgs,
  lib,
  ...
}:
let
  # Third-party signatures causing false positives (without .UNOFFICIAL suffix)
  # cspell:ignore Sanesecurity Porcupine wsdl sgen ign2 blurl jurlbl jurlbla phishtank spearl spamattach spamimg bofhland winnow lott
  ignoredSignatures = [
    # Overly broad Sanesecurity rule matching any PE with a 4-char InternalName (e.g. Proton wine-mono wsdl.exe, sgen.exe)
    "Porcupine.Malware.58887"
  ];

  localWhitelist = pkgs.writeText "clamav-local.ign2" (
    lib.concatMapStrings (sig: "${sig}\n") ignoredSignatures
  );

  # Sanesecurity mail-gateway feeds (archive filename heuristics, email phishing/spam/URL lists)
  # that cause heavy false positives when scanning developer workstations.
  # Maps fangfrisch sanesecurity option name -> local DB filename to prune via tmpfiles.
  disabledSanesecurityFeeds = {
    url_foxhole_filename = "foxhole_filename.cdb";
    url_foxhole_generic = "foxhole_generic.cdb";
    url_foxhole_js_cdb = "foxhole_js.cdb";
    url_foxhole_js_ndb = "foxhole_js.ndb";
    url_porcupine = "porcupine.ndb";
    url_phish = "phish.ndb";
    url_shelter = "shelter.ldb";
    url_junk = "junk.ndb";
    url_scam = "scam.ndb";
    url_lott = "lott.ndb";
    url_blurl = "blurl.ndb";
    url_jurlbl = "jurlbl.ndb";
    url_jurlbla = "jurlbla.ndb";
    url_phishtank = "phishtank.ndb";
    url_spear = "spear.ndb";
    url_spearl = "spearl.ndb";
    url_spamattach = "spamattach.hdb";
    url_spamimg = "spamimg.hdb";
    url_bofhland_cracked_url = "bofhland_cracked_URL.ndb";
    url_bofhland_malware_url = "bofhland_malware_URL.ndb";
    url_bofhland_phishing_url = "bofhland_phishing_URL.ndb";
    url_winnow_phish_complete_url = "winnow_phish_complete_url.ndb";
    url_winnow_spam_complete = "winnow_spam_complete.ndb";
    url_winnow_malware_links = "winnow_malware_links.ndb";
    url_winnow_extended_malware_links = "winnow_extended_malware_links.ndb";
  };
in
{
  services = {
    clamav = {

      # ClamAV Daemon
      daemon = {
        enable = true;
        # https://linux.die.net/man/5/clamd.conf
        settings = { };
      };

      # ClamAV Updater
      updater = {
        enable = true;
        interval = "daily";
        frequency = 12;
        # https://linux.die.net/man/5/freshclam.conf
        settings = {
        };
      };

      # ClamAV Fangfrisch Updater (Downloads community/unofficial signatures)
      fangfrisch = {
        enable = true;
        settings.sanesecurity = lib.mapAttrs (_: _: "disabled") disabledSanesecurityFeeds;
      };

      # ClamAV On-Access Real-time Scanner (disabled due to heavy overhead on Rust cargo builds)
      clamonacc = {
        enable = false;
      };

      # ClamAV Scanner (weekly scheduled scan)
      scanner = {
        enable = true;
        interval = "Sat *-*-* 04:00:00";
        scanDirectories = [
          "/etc"
          "/home"
          "/tmp"
          "/var/lib"
          "/var/tmp"
        ];
      };
    };
  };

  systemd = {
    tmpfiles.rules = [
      "L+ /var/lib/clamav/local.ign2 - - - - ${localWhitelist}"
    ]
    ++ lib.mapAttrsToList (_: file: "r /var/lib/clamav/${file}") disabledSanesecurityFeeds;

    services = {
      clamav-daemon.reloadTriggers = [
        localWhitelist
        (builtins.toJSON disabledSanesecurityFeeds)
      ];

      clamdscan.serviceConfig = {
        ExecStart = lib.mkForce "${pkgs.bash}/bin/bash -c '${config.services.clamav.package}/bin/clamdscan --multiscan --fdpass --infected --allmatch ${lib.concatStringsSep " " config.services.clamav.scanner.scanDirectories} 2> >(${pkgs.gnugrep}/bin/grep -v \"cli_realpath: Invalid arguments\" >&2); EXIT_CODE=$?; wait; exit $EXIT_CODE'";
      };
    };

    timers.clamdscan.timerConfig.Persistent = true;
  };
}

{
  config,
  lib,
  ...
}:
let
  cfg = config.active-group.thunderbird;

  userName = config.active-group.ldap.userName;

  calendars = import ./calendars.nix;
  custom = import ./custom.nix { inherit lib; };

  enabledCalendars = lib.attrsets.filterAttrs (
    calName: cal: cfg.calendars.${calName}.enable
  ) calendars;

  calendarNames = lib.attrsets.attrNames calendars;
  calendarCount = lib.length calendarNames;

  colors =
    if cfg.calendars.agCalendars.enable then
      lib.mergeAttrsList (
        lib.imap0 (i: name: {
          ${name} = {
            color = cfg.calendars.generateColors i calendarCount;
          };
        }) (lib.filter (calName: cfg.calendars.${calName}.enable) calendarNames)
      )
    else
      { };

  mkCal =
    {
      url,
      extra ? { },
    }:
    {
      remote = {
        type = "caldav";
        inherit url;
        inherit userName;
      };
      thunderbird = {
        enable = true;
        settings =
          id: lib.mapAttrs' (k: v: lib.nameValuePair "calendar.registry.calendar_${id}.${k}" v) extra;
      };
    };

  calendarOpts = lib.mkOption {
    type = lib.types.submodule {
      options = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = cfg.calendars.agCalendars.enable;
          description = "Wheather to enable the calendar.";
        };
        name = lib.mkOption {
          type = lib.types.nullOr lib.types.nonEmptyStr;
          description = "Display name for the calendar";
        };
        readOnly = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Wheather the calender should be editable.";
        };
        suppressAlarms = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Wheather the calender should notify on events.";
        };

        color = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          description = "Color for the calendar.";
        };

        notifications = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Notifications for events in the calendar.";
        };

        hide = lib.mkOption {
          type = lib.types.bool;
          default = cfg.calendars.agCalendars.hide;
          description = "Hide the calendar events.";
        };
      };
    };
  };
in
{
  options.active-group.thunderbird = {
    enable = lib.mkEnableOption "thunderbird";
    profile = lib.mkOption {
      type = lib.types.str;
      default = "ag";
      description = "The profile to be used for configuration.";
    };

    addresses.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the AG address book in thunderbird.";
    };
    calendars = lib.mkOption {
      type = lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Enable calendars in thunderbird.";
          };
          agCalendars = {
            enable = lib.mkEnableOption "agCalendars";

            hide = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "Hide the calendar events.";
            };
          };

          generateColors = lib.mkOption {
            type = lib.types.functionTo (lib.types.functionTo lib.types.nonEmptyStr);
            default = custom.grayscale;
            description = "Function for generating calendar colors.";
          };
        }
        // (lib.attrsets.genAttrs' calendarNames (calName: {
          name = calName;
          value = calendarOpts;
        }));
      };
    };
    email.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable AG email in thunderbird.";
    };

  };

  config = lib.mkIf cfg.enable {
    accounts = {
      calendar.accounts = lib.mkIf cfg.calendars.enable (
        lib.attrsets.zipAttrsWith
          (
            name: values:
            let
              calendarInfo = builtins.elemAt values 0;
              calendar = custom.transformCalendar (custom.mergeAttrsIgnoringNulls values);
            in
            mkCal {
              url = calendarInfo.url;
              extra = calendar;
            }
          )
          (
            let
              calendarOptions = lib.attrsets.filterAttrs (n: v: cfg.calendars.${n}.enable) (
                builtins.removeAttrs cfg.calendars [
                  "agCalendars"
                  "generateColors"
                  "enable"
                ]
              );
            in
            [
              enabledCalendars
              colors
              calendarOptions
            ]
          )
      );

      contact.accounts."AG Addressbuch" = lib.mkIf cfg.addresses.enable {
        remote = {
          inherit userName;
          url = "https://calendar.active-group.de/addressbook/cdf53880-4c47-8484-5da3-4967cc565ece";
          type = "carddav";
          passwordCommand = "carddav";
        };
        thunderbird.enable = true;
      };

      email.accounts.${config.active-group.ldap.fullName} = lib.mkIf cfg.email.enable {
        primary = true;
        userName = config.active-group.ldap.email;
        address = config.active-group.ldap.email;
        realName = config.active-group.ldap.fullName;
        signature = {
          showSignature = "append";
          text = ''
            ${config.active-group.ldap.fullName}
            ${config.active-group.ldap.email}
            ${lib.optionalString (
              config.active-group.ldap.phoneNumber != null
            ) config.active-group.ldap.phoneNumber}

            Active Group GmbH
            Hechinger Straße 12/1
            72072 Tübingen

            Sitz der Gesellschaft: Tübingen
            Registergericht: Amtsgericht Stuttgart, HRB 224404
            Geschäftsführer: Dr. Michael Sperber
            Aufsichtsratsvorsitzender: Helmut Dobretzberger
          '';
        };
        imap = {
          host = "mail.active-group.de";
          port = 993;
        };
        smtp = {
          host = "mail.active-group.de";
          port = 465;
        };
        thunderbird.enable = true;
      };
    };

    programs.thunderbird = {
      enable = true;
      profiles.${cfg.profile}.isDefault = true;
      settings = {
        "calendar.week.start" = 1;
      };
    };
  };
}

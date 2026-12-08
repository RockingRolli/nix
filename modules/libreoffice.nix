{ pkgs, ... }:

# LibreOffice office suite. Imported by desktop-work and laptop.
{
  environment.systemPackages = with pkgs; [
    libreoffice
    # Spell checking: LibreOffice ships no dictionaries of its own and picks
    # these up from the system profile.
    hunspell
    hunspellDicts.en_US
    hunspellDicts.de_DE
  ];
}

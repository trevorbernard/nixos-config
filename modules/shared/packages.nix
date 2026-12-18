{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.my.graphify;
in
{
  options.my.graphify.withOpenai = lib.mkEnableOption ''
    graphify's OpenAI backend. Pulls in openai and tiktoken, so leave it off
    on hosts with no OpenAI credentials to keep the closure small
  '';

  config = {
    programs.direnv.enable = true;

    environment.variables.EDITOR = "emacs";

    # rex-markdown's Rex action (markdown.lua) and Claude Code plugin, at
    # /run/current-system/sw/share/rex-markdown.
    environment.pathsToLink = [ "/share/rex-markdown" ];

    environment.systemPackages = with pkgs; [
      atuin
      clang
      claude-code
      cmake
      emacs-nox
      eza
      fzf
      gh
      git
      (graphify.override { inherit (cfg) withOpenai; })
      htop
      hunk
      libtool
      magic-wormhole
      mcp-nixos
      nil
      openspec
      rex-markdown
      ripgrep
      secretspec
      starship
      stow
      termcopy
      tig
      tmux
      tuicr
      tumbler
      zoxide
      zsh-completions
    ];
  };
}

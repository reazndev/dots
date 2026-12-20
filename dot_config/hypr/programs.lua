return {
    terminal = "ghostty --gtk-single-instance=false",
    -- Ghostty whose tabs and splits all run on the dev server (see ~/.local/bin/ghostty-dev).
    devTerminal = "$HOME/.local/bin/ghostty-dev",
    fileManager = "dolphin",
    regionScreenshot = 'mkdir -p "$HOME/Pictures" && hyprshot -m region -z -o "$HOME/Pictures"',
}

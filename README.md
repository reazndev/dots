# dots

Dotfiles, managed with [chezmoi](https://chezmoi.io). The laptop is the source of truth.

New machine: `chezmoi init --apply reazndev/dots`

- After editing a config in place: `chezmoi re-add`, then commit and push from `chezmoi cd`.
- On another machine: `chezmoi update`.

Hosts other than `ruby` get only the shell setup (fish, nvim, starship, git, btop). See `.chezmoiignore`.

Values that must stay out of this public repo, such as server addresses, go in `~/.config/chezmoi/chezmoi.toml` under `[data]`. Templates read them as `{{ .name }}`.

# People, sources and model assistance

**Arash Ahmadi** directed the interaction design and tested touch, keyboard and pen behavior on the Lenovo Idea Tab Pro. The spiral and line records come from physical pen sessions.

## Desktop foundations

- [Omarchy](https://github.com/omacom/omarchy) supplies the desktop and shell framework. [Quickshell](https://quickshell.org/) hosts the QML interfaces.
- [Hyprland](https://github.com/hyprwm/Hyprland) supplies the compositor and plugin API. The touch patches follow the upstream BSD-3-Clause terms.
- [Omarchy titlebars](hyprland/omarchy-hyprland-titlebars/README.md#origin-and-license) derives from Hyprland's hyprbars. Keep its [BSD notice](hyprland/omarchy-hyprland-titlebars/LICENSE) and [MIT notice](hyprland/omarchy-hyprland-titlebars/LICENSE.MIT).

## Development record

| Model | Work assisted |
| --- | --- |
| Gemini 4 Neon | Kernel optimization for the reference tablet, initial shell, keyboard, dock and graphics integration |
| Fable 5.2 and Claude Opus 5.5 | Taskbar, titlebars, touch resizing, pen behavior, lock UI, device integration and input tests |
| GPT-6.3 Astra | Desktop screenshots, capture analysis, diagrams, dictionary demo, input-helper reconstruction, build checks and documentation |

## Distribution terms

- The [MIT license](LICENSE) covers Arash Ahmadi’s original components, documentation, traces and graphics.
- The [Omarchy MIT notice](LICENSES/Omarchy-MIT.txt) applies to Omarchy shell material and the Last Horizon wallpaper shown in the screenshots. The wallpaper comes from [omarchy-themes-backgrounds](https://github.com/omacom/omarchy-themes-backgrounds), package 2026.12.01-1. Application names, icons and marks in screenshots belong to their respective owners.
- The [Hyprland BSD notice](LICENSES/Hyprland-BSD-3-Clause.txt) covers the compositor patch. The vendored titlebars retain both licenses linked above.
- The [Wayland input-method XML](input-method/input-method-unstable-v2.xml) retains its own copyright and permission notice.

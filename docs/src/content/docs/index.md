---
title: Storyteller
description: Discovery and rendering of UI stories in Roblox.
template: splash
hero:
  tagline: Discovery and rendering of UI stories in Roblox, powering Flipbook.
  image:
    file: ../../assets/logo.png
    alt: Storyteller logo
  actions:
    - text: API Reference
      link: /storyteller/api/
      icon: right-arrow
    - text: Story Format
      link: /storyteller/reference/story-format/
      icon: document
      variant: secondary
---

Storyteller is a package for the discovery and rendering of UI stories and powers our storybook plugin [Flipbook](https://github.com/flipbook-labs/flipbook).

## Features

- Discover Storybooks and their Story modules
- Render stories written in [React](https://github.com/jsdotlua/react-lua), [Fusion](https://elttob.uk/Fusion/), [Roact](https://github.com/Roblox/roact/), Iris, Vide, and generic Roblox Gui instances
- Partial compatibility with [UI Labs](https://pepeeltoro41.github.io/ui-labs/) and [Hoarcekat](https://github.com/Kampfkarren/hoarcekat/)

## Installation

### Wally

```toml
[dependencies]
Storyteller = "flipbook-labs/storyteller@x.x.x"
```

### Roblox Model

Download a copy of the `.rbxm` from the [latest release](https://github.com/flipbook-labs/storyteller/releases/latest) under the Assets section, then drag and drop the file into Roblox Studio to add it to your experience.

## Resources

To learn how to use Storyteller, browse the [API Reference](/storyteller/api/) or read the [Story Format](/storyteller/reference/story-format/) specification.

## Contributing

Contributions are welcome. View the [contributing guide](/storyteller/contributing/) to get started.

## License

The contents of this repository are available under the MIT License. For full license text, see [LICENSE](https://github.com/flipbook-labs/storyteller/blob/main/LICENSE).

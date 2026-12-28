# Cula, a Cubyz Launcher

[Cubyz](https://github.com/PixelGuys/Cubyz) is a 3D voxel sandbox game with great addon support and hopefully future modding support.
But managing which addons are installed / Cubyz versions can become tedious. Cula aims to provide an easy to use interface to select Cubyz versions, create profiles for addons and even (later) manage mods. 

This project is written in [Zig](https://ziglang.org) (like Cubyz) with [DVUI](https://github.com/david-vanderson/dvui) a Zig UI library that supports multiple backends. The plan is to structure the addon explorer so it can also be built as a web app via a build flag.

Currently Cula is still in its infancy, but these goals are (for now) planned in these 3 tiers of priority:
(When T1 is finished the first release will happen and all other goals in the tiers will be moved to issues)

### T1:
- [ ] Launching Cubyz (so that Cula is even a launcher...)
- [ ] Profiles
- [ ] Download Cubyz versions (source code)
- [ ] Build Cubyz locally
- [ ] Edit launchconfig.zon 

### T2:
- [ ] Download new Cubyz releases (GitHub releases directly instead of building source)
- [ ] Simple Addon management (-> one asset folder per profile)
- [ ] Release Notes renderer for Cubyz releases
- [ ] Addon explorer (either via known registries or host our own)
- [ ] cubyzDir management / Account management
- [ ] Support Windows
- [ ] Support macos

### T3:
- [ ] Allow adding .patch files to Cubyz profiles.
- [ ] Simple Mod management / Mod Explorer ( for this a lot has to be first done on the Cubyz side)
- [ ] Mirrors of Cubyz / fork support

## Running Cula

There’s no release yet, so build from source. For that `zig 0.17.x` is needed.

```sh
zig build run
```

To use a separate Cula directory (e.g. during development, to avoid touching your normal `.cula` directory), set `CULA_DIR`:

```sh
CULA_DIR="$HOME/.cula-dev" zig build run
```

## Contributing

Check out the [Contributing Guidelines](docs/CONTRIBUTING.md)

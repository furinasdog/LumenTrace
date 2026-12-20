# Development

Use Python 3.10 or later. The build reads the working tree and uses only the standard library.

```sh
python -m unittest discover -s tests -v
python scripts/validate.py --matrix
python build.py
```

The optional matrix needs glslangValidator on PATH. It expands includes and checks stage linkage, profiles, dimensions and Voxy callback signatures. Verify Iris directives, the actual voxel image and the rendered frame on a client as well.

Shared modules live in shaders/lib and pass implementations in shaders/passes. The build writes per-dimension entry points directly into the ZIP. Preserve the scene-linear RGB convention until the display pass.

When releasing, update VERSION and CHANGELOG.md together. Run the tests, inspect a daytime and a rainy view with a fixed camera, then push to main. The release job builds and publishes the Iris archive and a matching SHA-256 file. Keep game data and reference packs outside Git.

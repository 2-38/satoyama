# View-dependent daylight

Satoyama's daylight table is generated from equations, with no photographic input or third-party code. It is a sea-level clear-sky model. Weather, nighttime light, exposure and the tabletop are separate choices in the renderer.

## Coordinates and use

Load Daylight.rgba16f as a single linear 3D RGBA16Float texture on a little-endian machine. Width 96 (elevation of the viewing direction), height 72 (azimuth separation from the sun), depth 64 (solar elevation, including twilight). Width is the fastest varying coordinate. Row stride 768 bytes. Each plane is 55,296 bytes. Total 3,538,944 bytes. The example in lookup.metal uses clamping, linear interpolation over all three axes, no mipmaps, and offsets to texel centres. The nonlinear solar coordinate puts bin 16 exactly on the horizon.

The RGB channels represent relative incident clear-sky radiance under unit solar irradiance. The fourth channel is an estimate of diffuse horizontal irradiance divided by π, expressed as luminance and evaluated from the first three orders. It can serve for gradual exposure, not opacity. The table excludes the solar disk and the moon. Its altitude domain is −12 to +90 degrees. Fade to a separate night model before the lower limit. A camera aimed down at the tabletop need not sample this lookup. Clouds and rain can reduce direct illumination, desaturate the sky and add reflected illumination. The world's simulated day length and sun directions need not match a real ephemeris.

## Computation

The solver integrates along curved-planet sight lines through attenuating air. It uses an exponential molecular density at 8 km scale height, exponential aerosols at 1.2 km, and triangular ozone absorption at 10–40 km. Direct scattering uses Rayleigh and Cornette–Shanks phase functions. Aerosol albedo is 0.9 with asymmetry 0.8. Solar transmittance is precomputed using a spherical optical path and a smoothed solar limb. The angular mean from each preceding scattering order is sampled along later rays. Three such orders supplement the first. The method treats secondary scattering as isotropic and uses a diffuse ground. The design uses three representative colour bands, fixed clear-air composition, and no polarization or refraction.

For the optical coefficients and rendering background see [Hillaire 2020, especially table 1](https://sebh.github.io/publications/egsr2020.pdf) and [Bruneton’s reference atmospheric model](https://ebruneton.github.io/precomputed_atmospheric_scattering/atmosphere/demo/demo.cc.html). The ground reflectance, geometry, dimensions, quadrature, explicit low-order iteration, mapping and display controls are specific to Satoyama. The solver does not reproduce either paper's full algorithm.

## Independent generation and numeric check

```sh
c++ -std=c++17 -O3 -ffp-contract=off sky.cpp -o sky
./sky > reference.csv
python3 -IB audit_sky.py .
```

The test requires NumPy. A compiler supporting OpenMP can use -fopenmp to speed up generation with the same per-cell work. Different compilers may produce small floating point differences. The test checks dimensions, half-float encoding, signs, azimuthal invariance at zenith and a comparison against a more highly sampled version of the same model. It covers 300 directions with 320 intervals instead of the baked 96 along the upward line of sight. This measures interpolation and quadrature error, not agreement with actual meteorological measurements. The simple response curve in this check only serves to compare error across different brightness levels.

# PLATEAU KML Roof Envelope Reducer

This standalone MATLAB utility reduces a PLATEAU LoD2 KML building model to
simplified, roof-extruded geometry for urban ray tracing.

The reducer reads large KML files with a streaming parser, identifies roof-like
surfaces, groups nearby roof polygons by height, simplifies their exterior
boundaries, and writes the resulting polygons with KML extrusion enabled.

## Author

Saqib Mehdi<br>
Institute of Geodesy and Geoinformatics<br>
Wroclaw University of Environmental and Life Sciences<br>
Wroclaw, Poland<br>
saqib.mehdi@upwr.edu.pl

## Requirements

- MATLAB with `polyshape` and `boundary`
- A PLATEAU LoD2 model exported to KML

The streaming parser expects standard, unprefixed KML elements such as
`<Placemark>`, `<Polygon>`, and `<coordinates>`.

## Usage

```matlab
options = struct( ...
    'method', 'reduced', ...
    'parser', 'stream', ...
    'streamOutput', true);

summary = reduce_plateau_kml_to_roof_envelopes( ...
    'C:\path\to\plateau_lod2.kml', ...
    'C:\path\to\output_folder', ...
    options);

disp(summary.roofKml)
```

If the output folder is omitted, the function creates a folder beside the
input KML.

## Outputs

- `<source>_roof_envelopes.kml`: reduced roof-extruded model
- `<source>_roof_envelopes_summary.csv`: per-building reduction summary
- `<source>_roof_envelopes_summary.mat`: MATLAB summary and applied options

## Default geometric reduction

The default settings:

- estimate each building base from the second percentile of its vertex heights;
- retain roof-like surfaces at least 1 m above the estimated base;
- discard projected roof pieces smaller than 2 m²;
- group roof pieces whose mean heights differ by no more than 1 m;
- merge and simplify nearby exterior roof boundaries;
- remove contained roof pieces and likely rooftop furniture;
- retain up to 160 vertices per output boundary; and
- write each retained boundary as an absolute-altitude extruded KML polygon.

## Geometric scope

The output is a computational approximation. Courtyard holes are removed,
nearby roof pieces may be joined, small elevated structures may be omitted,
and KML extrusion connects retained roof boundaries toward the terrain. The
term simplified roof-envelope model describes the output. Official PLATEAU
level-of-detail conversion definitions are outside the scope of this utility.

## Citation

Citation metadata is provided in [`CITATION.cff`](CITATION.cff).

## License

No reuse license has yet been assigned. Contact the author before redistributing
or modifying the source code.

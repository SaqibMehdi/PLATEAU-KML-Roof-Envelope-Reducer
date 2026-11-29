function summary = reduce_plateau_kml_to_roof_envelopes(inputKml, outDir, options)
%REDUCE_PLATEAU_KML_TO_ROOF_ENVELOPES Create simplified roof envelopes.
%
% Author: Saqib Mehdi
% Affiliation: Institute of Geodesy and Geoinformatics,
%              Wroclaw University of Environmental and Life Sciences,
%              Wroclaw, Poland
% Email: saqib.mehdi@upwr.edu.pl
%
% The default reduced method identifies roof-like surfaces, groups nearby
% roof polygons by height, simplifies their exterior boundaries, and writes
% the resulting polygons with KML extrusion enabled. Set options.method to
% 'direct' to retain the individual qualifying roof polygons.

if nargin < 3 || isempty(options)
    options = struct();
end
options = default_options(options);

if nargin < 1 || isempty(inputKml)
    error('An input PLATEAU KML file is required.');
end
[~, baseName] = fileparts(inputKml);
if nargin < 2 || isempty(outDir)
    outDir = fullfile(fileparts(inputKml), [baseName '_roof_envelopes']);
end
if ~isfolder(outDir)
    mkdir(outDir);
end

if options.suppressPolyshapeRepairWarnings
    polyshapeRepairWarningState = warning('off', 'MATLAB:polyshape:repairedBySimplify');
    polyshapeRepairWarningCleanup = onCleanup(@() warning(polyshapeRepairWarningState)); %#ok<NASGU>
end

if strcmpi(options.parser, 'stream')
    summary = reduce_kml_streaming(inputKml, outDir, baseName, options);
    return
end

doc = xmlread(char(inputKml));
placemarks = find_nodes_by_name(doc, 'Placemark');
buildingIds = get_building_ids(options, numel(placemarks));

roofKml = fullfile(outDir, [baseName '_roof_envelopes.kml']);
matFile = fullfile(outDir, [baseName '_roof_envelopes_summary.mat']);
csvFile = fullfile(outDir, [baseName '_roof_envelopes_summary.csv']);

if strcmpi(options.method, 'reduced')
    docName = sprintf('%s reduced extruded roofs', baseName);
else
    docName = sprintf('%s extruded roofs', baseName);
end

records = empty_record();
records = records([]);
rows = repmat(empty_row(), 0, 1);
recordCount = 0;
fid = -1;

fprintf('Reducing PLATEAU KML to roof polygons only: %s\n', inputKml);
fprintf('Placemarks selected: %d of %d\n', numel(buildingIds), numel(placemarks));

try
    if options.streamOutput
        fid = open_roof_kml_writer(roofKml, docName, inputKml);
    end

    for k = 1:numel(buildingIds)
        b = buildingIds(k);
        if b < 1 || b > numel(placemarks)
            warning('PLATEAU:BuildingId', 'Placemark %d is outside valid range 1:%d.', b, numel(placemarks));
            continue
        end

        polys = parse_kml_polygons(placemarks{b});
        if isempty(polys)
            continue
        end

        if strcmpi(options.method, 'reduced')
            [roofRecords, info] = reduced_roof_records_from_placemark(polys, b, options);
        else
            [roofRecords, info] = roof_records_from_placemark(polys, b, options);
        end
        if isempty(roofRecords)
            continue
        end

        if options.streamOutput
            write_roof_kml_records(fid, roofRecords);
            recordCount = recordCount + numel(roofRecords);
        else
            records = [records; roofRecords(:)]; %#ok<AGROW>
            recordCount = numel(records);
        end
        rows(end+1) = make_row(b, numel(polys), info); %#ok<AGROW>

        if mod(k, options.progressEveryBuildings) == 0 || k == numel(buildingIds)
            fprintf('  %d/%d placemarks checked, %d roof polygons ready\n', ...
                k, numel(buildingIds), recordCount);
        end
    end

    if options.streamOutput
        close_roof_kml_writer(fid);
        fid = -1;
    else
        write_roof_kml(records, roofKml, docName, inputKml);
    end
catch ME
    if fid > 0
        close_roof_kml_writer(fid);
    end
    rethrow(ME);
end

if ~isempty(rows)
    writetable(struct2table(rows), csvFile);
end

summary = struct();
summary.sourceFile = string(inputKml);
summary.outputDir = string(outDir);
summary.roofKml = string(roofKml);
summary.summaryMat = string(matFile);
summary.summaryCsv = string(csvFile);
summary.totalPlacemarksInFile = numel(placemarks);
summary.selectedPlacemarks = buildingIds(:).';
summary.convertedBuildings = numel(rows);
summary.roofPolygonCount = recordCount;
summary.options = options;
summary.buildings = rows;
save(matFile, 'summary');

fprintf('Wrote extruded roof KML: %s\n', roofKml);
end

function options = default_options(options)
options = set_default(options, 'method', 'reduced');
options = set_default(options, 'parser', 'stream');
options = set_default(options, 'streamOutput', true);
options = set_default(options, 'countTotalPlacemarks', true);
options = set_default(options, 'buildingIds', []);
options = set_default(options, 'basePercentile', 2);
options = set_default(options, 'horizontalToleranceM', 0.35);
options = set_default(options, 'minimumRoofHeightAboveBaseM', 1.0);
options = set_default(options, 'roofNormalMinAbsZ', 0.35);
options = set_default(options, 'minimumProjectedAreaM2', 0.05);
options = set_default(options, 'minimumRoofAreaM2', 2.0);
options = set_default(options, 'removeRoofCapStrips', false);
options = set_default(options, 'roofCapStripMaxWidthM', 2.0);
options = set_default(options, 'roofCapStripMinAspectRatio', 4.0);
options = set_default(options, 'roofCapStripMaxCompactness', 0.22);
options = set_default(options, 'roofCapStripMaxAreaFraction', 0.20);
options = set_default(options, 'roofHeightToleranceM', 1.0);
options = set_default(options, 'roofClusterDistanceM', 8.0);
options = set_default(options, 'removeContainedRoofPieces', true);
options = set_default(options, 'containedRoofCentroidToleranceM', 0.25);
options = set_default(options, 'containedRoofOverlapFraction', 0.90);
options = set_default(options, 'useExteriorRoofEnvelope', true);
options = set_default(options, 'exteriorBoundaryShrinkFactor', 0.75);
options = set_default(options, 'removeContainedRooftopFurniture', true);
options = set_default(options, 'rooftopFurnitureMaxAreaFraction', 0.70);
options = set_default(options, 'rooftopFurnitureMinOverlapFraction', 0.70);
options = set_default(options, 'rooftopFurnitureMinHeightAboveHostM', 1.0);
options = set_default(options, 'minimumGroupAreaFraction', 0.08);
options = set_default(options, 'preserveSeparatedSmallRoofGroups', true);
options = set_default(options, 'separatedSmallRoofMinHeightM', 5.0);
options = set_default(options, 'maximumVertices', 160);
options = set_default(options, 'progressEveryBuildings', 100);
options = set_default(options, 'suppressPolyshapeRepairWarnings', true);
end

function summary = reduce_kml_streaming(inputKml, outDir, baseName, options)
roofKml = fullfile(outDir, [baseName '_roof_envelopes.kml']);
matFile = fullfile(outDir, [baseName '_roof_envelopes_summary.mat']);
csvFile = fullfile(outDir, [baseName '_roof_envelopes_summary.csv']);

if strcmpi(options.method, 'reduced')
    docName = sprintf('%s reduced extruded roofs', baseName);
else
    docName = sprintf('%s extruded roofs', baseName);
end

selectedOnly = isfield(options, 'buildingIds') && ~isempty(options.buildingIds);
if selectedOnly
    selectedIds = unique(options.buildingIds(:).', 'stable');
    maxSelectedId = max(selectedIds);
    totalForProgress = numel(selectedIds);
else
    selectedIds = [];
    maxSelectedId = inf;
    if options.countTotalPlacemarks
        totalForProgress = count_kml_placemarks(inputKml);
    else
        totalForProgress = NaN;
    end
end

fprintf('Reducing PLATEAU KML to roof polygons only: %s\n', inputKml);
fprintf('Parser: stream\n');
if selectedOnly
    fprintf('Placemarks selected: %d\n', numel(selectedIds));
else
    fprintf('Placemarks selected: all');
    if isfinite(totalForProgress)
        fprintf(' (%d)\n', totalForProgress);
    else
        fprintf('\n');
    end
end

fidIn = fopen(inputKml, 'r');
if fidIn < 0
    error('Cannot open KML file: %s', inputKml);
end
fidOut = -1;
rows = repmat(empty_row(), 0, 1);
recordCount = 0;
placemarkIndex = 0;
selectedChecked = 0;

try
    fidOut = open_roof_kml_writer(roofKml, docName, inputKml);
    buffer = '';
    eofReached = false;
    doneReading = false;
    chunkSize = 4 * 1024 * 1024;

    while ~doneReading
        if ~eofReached
            chunk = fread(fidIn, [1 chunkSize], '*char');
            if isempty(chunk)
                eofReached = true;
            else
                buffer = [buffer chunk]; %#ok<AGROW>
            end
        end

        processedBlock = false;
        while true
            startIdx = strfind(buffer, '<Placemark');
            if isempty(startIdx)
                if eofReached
                    doneReading = true;
                    buffer = '';
                elseif numel(buffer) > 32
                    buffer = buffer(max(1, end-31):end);
                end
                break
            end

            if startIdx(1) > 1
                buffer = buffer(startIdx(1):end);
            end

            endIdx = strfind(buffer, '</Placemark>');
            if isempty(endIdx)
                if eofReached
                    doneReading = true;
                    buffer = '';
                end
                break
            end

            blockEnd = endIdx(1) + numel('</Placemark>') - 1;
            placemarkText = buffer(1:blockEnd);
            buffer = buffer(blockEnd+1:end);
            placemarkIndex = placemarkIndex + 1;
            processedBlock = true;

            if selectedOnly
                usePlacemark = any(selectedIds == placemarkIndex);
            else
                usePlacemark = true;
            end

            if usePlacemark
                selectedChecked = selectedChecked + 1;
                polys = parse_kml_polygons_from_text(placemarkText);
                if ~isempty(polys)
                    if strcmpi(options.method, 'reduced')
                        [roofRecords, info] = reduced_roof_records_from_placemark(polys, placemarkIndex, options);
                    else
                        [roofRecords, info] = roof_records_from_placemark(polys, placemarkIndex, options);
                    end
                    if ~isempty(roofRecords)
                        write_roof_kml_records(fidOut, roofRecords);
                        recordCount = recordCount + numel(roofRecords);
                        rows(end+1) = make_row(placemarkIndex, numel(polys), info); %#ok<AGROW>
                    end
                end
            end

            if selectedOnly
                progressIndex = selectedChecked;
                progressTotal = totalForProgress;
            else
                progressIndex = placemarkIndex;
                progressTotal = totalForProgress;
            end
            if progressIndex > 0 && (mod(progressIndex, options.progressEveryBuildings) == 0 || ...
                    (isfinite(progressTotal) && progressIndex == progressTotal))
                if isfinite(progressTotal)
                    fprintf('  %d/%d placemarks checked, %d roof polygons ready\n', ...
                        progressIndex, progressTotal, recordCount);
                else
                    fprintf('  %d placemarks checked, %d roof polygons ready\n', ...
                        progressIndex, recordCount);
                end
            end

            if selectedOnly && placemarkIndex >= maxSelectedId
                doneReading = true;
                buffer = '';
                break
            end
        end

        if eofReached && ~processedBlock
            doneReading = true;
        end
    end

    close_roof_kml_writer(fidOut);
    fidOut = -1;
    fclose(fidIn);
    fidIn = -1;
catch ME
    if fidOut > 0
        close_roof_kml_writer(fidOut);
    end
    if fidIn > 0
        fclose(fidIn);
    end
    rethrow(ME);
end

if ~isempty(rows)
    writetable(struct2table(rows), csvFile);
end

summary = struct();
summary.sourceFile = string(inputKml);
summary.outputDir = string(outDir);
summary.roofKml = string(roofKml);
summary.summaryMat = string(matFile);
summary.summaryCsv = string(csvFile);
summary.totalPlacemarksInFile = totalForProgress;
summary.selectedPlacemarks = selectedIds;
summary.convertedBuildings = numel(rows);
summary.roofPolygonCount = recordCount;
summary.options = options;
summary.buildings = rows;
save(matFile, 'summary');

fprintf('Wrote extruded roof KML: %s\n', roofKml);
end

function n = count_kml_placemarks(inputKml)
n = 0;
fid = fopen(inputKml, 'r');
if fid < 0
    error('Cannot open KML file: %s', inputKml);
end
cleanup = onCleanup(@() close_open_file(fid));
tag = '<Placemark';
tail = '';
chunkSize = 4 * 1024 * 1024;
while true
    chunk = fread(fid, [1 chunkSize], '*char');
    if isempty(chunk)
        break
    end
    text = [tail chunk]; %#ok<AGROW>
    n = n + numel(strfind(text, tag));
    keepCount = min(numel(text), numel(tag) - 1);
    tail = text(end-keepCount+1:end);
end
clear cleanup
end

function options = set_default(options, name, value)
if ~isfield(options, name) || isempty(options.(name))
    options.(name) = value;
end
end

function buildingIds = get_building_ids(options, nBuildings)
if isfield(options, 'buildingIds') && ~isempty(options.buildingIds)
    buildingIds = unique(options.buildingIds(:).', 'stable');
else
    buildingIds = 1:nBuildings;
end
end

function row = empty_row()
row = struct('placemarkIndex', NaN, 'rawPolygons', NaN, ...
    'candidateRoofs', NaN, 'roofCapStripsRemoved', NaN, ...
    'heightGroups', NaN, 'roofPolygons', NaN, 'baseHeight', NaN, ...
    'topHeight', NaN, 'areaM2', NaN);
end

function row = make_row(placemarkIndex, rawCount, info)
row = empty_row();
row.placemarkIndex = placemarkIndex;
row.rawPolygons = rawCount;
row.candidateRoofs = info.candidateRoofs;
row.roofCapStripsRemoved = info.roofCapStripsRemoved;
row.heightGroups = info.heightGroups;
row.roofPolygons = info.roofPolygons;
row.baseHeight = info.baseHeight;
row.topHeight = info.topHeight;
row.areaM2 = info.areaM2;
end

function rec = empty_record()
rec = struct('name', '', 'role', '', 'buildingIndex', NaN, ...
    'roofIndex', NaN, 'faceIndex', NaN, 'height', NaN, ...
    'baseHeight', NaN, 'llh', []);
end

function [records, info] = roof_records_from_placemark(polys, placemarkIndex, options)
records = empty_record();
records = records([]);
info = struct('candidateRoofs', 0, 'roofCapStripsRemoved', 0, ...
    'heightGroups', 0, 'roofPolygons', 0, 'baseHeight', NaN, ...
    'topHeight', NaN, 'areaM2', 0);

allPts = vertcat(polys{:});
[~, ~, lat0, lon0] = local_origin(allPts);
baseHeight = percentile(allPts(:,3), options.basePercentile);
info.baseHeight = baseHeight;

roofs = make_roof_surfaces(polys, lat0, lon0, baseHeight, options);
info.candidateRoofs = numel(roofs);
if isempty(roofs)
    return
end

roofIndex = 0;
for i = 1:numel(roofs)
    llh = close_ring(roofs(i).llh);
    if size(llh,1) < 4
        continue
    end
    roofIndex = roofIndex + 1;
    rec = empty_record();
    rec.name = sprintf('P%06d_roof%03d', placemarkIndex, roofIndex);
    rec.role = 'roof';
    rec.buildingIndex = placemarkIndex;
    rec.roofIndex = roofIndex;
    rec.faceIndex = i;
    rec.height = roofs(i).zMean;
    rec.baseHeight = baseHeight;
    rec.llh = llh;
    records(end+1,1) = rec; %#ok<AGROW>
end

info.heightGroups = 0;
info.roofPolygons = roofIndex;
info.topHeight = max([roofs.zMean], [], 'omitnan');
info.areaM2 = sum([roofs.areaXY], 'omitnan');
end

function [records, info] = reduced_roof_records_from_placemark(polys, placemarkIndex, options)
records = empty_record();
records = records([]);
info = struct('candidateRoofs', 0, 'roofCapStripsRemoved', 0, ...
    'heightGroups', 0, 'roofPolygons', 0, 'baseHeight', NaN, ...
    'topHeight', NaN, 'areaM2', 0);

allPts = vertcat(polys{:});
[~, ~, lat0, lon0] = local_origin(allPts);
baseHeight = percentile(allPts(:,3), options.basePercentile);
info.baseHeight = baseHeight;

roofs = make_roof_surfaces(polys, lat0, lon0, baseHeight, options);
info.candidateRoofs = numel(roofs);
if isempty(roofs)
    return
end

areas = [roofs.areaXY];
roofs = roofs(areas >= options.minimumRoofAreaM2);
if isempty(roofs)
    return
end

[roofs, capCount] = remove_roof_cap_strips(roofs, options);
info.roofCapStripsRemoved = capCount;
if isempty(roofs)
    return
end

groups = group_roofs_by_height(roofs, options);
groups = remove_contained_roof_pieces(groups, options);
groups = use_exterior_roof_envelopes(groups, options);
groups = remove_contained_rooftop_furniture(groups, options);
groups = filter_small_roof_groups(groups, options);
if isempty(groups)
    return
end

roofIndex = 0;
for g = 1:numel(groups)
    for p = 1:numel(groups(g).polygons)
        xy = trim_vertices(close_xy(groups(g).polygons{p}), options.maximumVertices);
        if size(xy,1) < 4
            continue
        end
        roofIndex = roofIndex + 1;
        zTop = groups(g).zMean;
        xyz = [xy, repmat(zTop, size(xy,1), 1)];
        rec = empty_record();
        rec.name = sprintf('P%06d_roof%03d', placemarkIndex, roofIndex);
        rec.role = 'roof';
        rec.buildingIndex = placemarkIndex;
        rec.roofIndex = roofIndex;
        rec.faceIndex = 0;
        rec.height = zTop;
        rec.baseHeight = baseHeight;
        rec.llh = local_xyz_to_llh(xyz, lat0, lon0);
        records(end+1,1) = rec; %#ok<AGROW>
    end
end

info.heightGroups = numel(groups);
info.roofPolygons = roofIndex;
info.topHeight = max([groups.zMean], [], 'omitnan');
info.areaM2 = sum([groups.areaM2], 'omitnan');
end

function roofs = make_roof_surfaces(polys, lat0, lon0, baseHeight, options)
roofs = repmat(struct('llh', [], 'xyz', [], 'xy', [], 'zMean', NaN, ...
    'zMin', NaN, 'zMax', NaN, 'areaXY', NaN, 'normal', [NaN NaN NaN]), 0, 1);

for i = 1:numel(polys)
    llh = close_ring(polys{i});
    xyz = close_xyz(llh_to_local_m(llh, lat0, lon0));
    if size(xyz,1) < 4
        continue
    end

    xy = close_xy(xyz(:,1:2));
    areaXY = abs(polyarea(xy(:,1), xy(:,2)));
    zMin = min(xyz(:,3), [], 'omitnan');
    zMax = max(xyz(:,3), [], 'omitnan');
    zMean = mean(xyz(:,3), 'omitnan');
    zRange = zMax - zMin;
    [~, normal] = polygon_area_normal(xyz);
    normalZ = abs(normal(3));

    isHorizontal = zRange <= options.horizontalToleranceM;
    isRoofLike = isHorizontal || normalZ >= options.roofNormalMinAbsZ;
    aboveBase = zMean > baseHeight + options.minimumRoofHeightAboveBaseM;
    enoughArea = areaXY >= options.minimumProjectedAreaM2;
    if ~(isRoofLike && aboveBase && enoughArea)
        continue
    end

    roofs(end+1) = struct('llh', llh, 'xyz', xyz, 'xy', xy, ...
        'zMean', zMean, 'zMin', zMin, 'zMax', zMax, ...
        'areaXY', areaXY, 'normal', normal); %#ok<AGROW>
end
end

function [roofs, removedCount] = remove_roof_cap_strips(roofs, options)
removedCount = 0;
if ~options.removeRoofCapStrips || numel(roofs) < 2
    return
end

metrics = repmat(struct('area', NaN, 'width', NaN, 'aspect', NaN, ...
    'compactness', NaN), numel(roofs), 1);
for i = 1:numel(roofs)
    metrics(i) = polygon_strip_metrics(roofs(i).xy);
end

areas = [metrics.area];
maxArea = max(areas, [], 'omitnan');
if ~isfinite(maxArea) || maxArea <= 0
    return
end

remove = false(size(roofs));
for i = 1:numel(roofs)
    smallComparedToRoof = metrics(i).area <= options.roofCapStripMaxAreaFraction * maxArea;
    stripLike = metrics(i).width <= options.roofCapStripMaxWidthM && ...
        metrics(i).aspect >= options.roofCapStripMinAspectRatio && ...
        metrics(i).compactness <= options.roofCapStripMaxCompactness;
    remove(i) = stripLike && smallComparedToRoof;
end

if all(remove)
    remove(:) = false;
end

removedCount = nnz(remove);
roofs = roofs(~remove);
end

function groups = group_roofs_by_height(roofs, options)
[~, order] = sort([roofs.zMean]);
roofs = roofs(order);
groups = repmat(struct('zRef', NaN, 'zMean', NaN, 'zMin', NaN, ...
    'zMax', NaN, 'zWeightedSum', 0, 'zAreaWeight', 0, ...
    'areaM2', NaN, 'polygons', {{}}), 0, 1);

for i = 1:numel(roofs)
    placed = false;
    weight = max(roofs(i).areaXY, eps);
    for g = 1:numel(groups)
        if abs(roofs(i).zMean - groups(g).zRef) <= options.roofHeightToleranceM
            groups(g).polygons{end+1} = roofs(i).xy;
            groups(g).zWeightedSum = groups(g).zWeightedSum + roofs(i).zMean * weight;
            groups(g).zAreaWeight = groups(g).zAreaWeight + weight;
            groups(g).zMean = groups(g).zWeightedSum / groups(g).zAreaWeight;
            groups(g).zMin = min(groups(g).zMin, roofs(i).zMin);
            groups(g).zMax = max(groups(g).zMax, roofs(i).zMax);
            placed = true;
            break
        end
    end
    if ~placed
        groups(end+1) = struct('zRef', roofs(i).zMean, 'zMean', roofs(i).zMean, ...
            'zMin', roofs(i).zMin, 'zMax', roofs(i).zMax, ...
            'zWeightedSum', roofs(i).zMean * weight, 'zAreaWeight', weight, ...
            'areaM2', NaN, ...
            'polygons', {{roofs(i).xy}}); %#ok<AGROW>
    end
end

for g = 1:numel(groups)
    [~, pieces, areaM2] = union_roof_polygons(groups(g).polygons);
    groups(g).polygons = pieces;
    groups(g).areaM2 = areaM2;
end
end

function groups = remove_contained_roof_pieces(groups, options)
if ~options.removeContainedRoofPieces || isempty(groups)
    return
end

pieces = repmat(struct('group', [], 'piece', [], 'poly', [], 'area', NaN, ...
    'centroid', [NaN NaN], 'zMean', NaN, 'remove', false), 0, 1);
for g = 1:numel(groups)
    for p = 1:numel(groups(g).polygons)
        poly = close_xy(groups(g).polygons{p});
        if size(poly,1) < 4
            continue
        end
        pieces(end+1).group = g; %#ok<AGROW>
        pieces(end).piece = p;
        pieces(end).poly = poly;
        pieces(end).area = abs(polyarea(poly(:,1), poly(:,2)));
        pieces(end).centroid = polygon_centroid_xy(poly);
        pieces(end).zMean = groups(g).zMean;
        pieces(end).remove = false;
    end
end

for i = 1:numel(pieces)
    for j = 1:numel(pieces)
        if i == j || pieces(i).area >= pieces(j).area
            continue
        end
        closeHeight = abs(pieces(i).zMean - pieces(j).zMean) <= options.roofHeightToleranceM;
        if closeHeight && polygon_inside_or_near_polygon(pieces(i).poly, pieces(j).poly, options)
            pieces(i).remove = true;
            break
        end
    end
end

for g = 1:numel(groups)
    keepPolys = {};
    for p = 1:numel(groups(g).polygons)
        idx = find([pieces.group] == g & [pieces.piece] == p, 1);
        if isempty(idx) || ~pieces(idx).remove
            keepPolys{end+1} = groups(g).polygons{p}; %#ok<AGROW>
        end
    end
    if isempty(keepPolys)
        groups(g).polygons = {};
        groups(g).areaM2 = 0;
    else
        [~, keepPolys, areaM2] = union_roof_polygons(keepPolys);
        groups(g).polygons = keepPolys;
        groups(g).areaM2 = areaM2;
    end
end
groups = groups([groups.areaM2] > 0);
end

function groups = use_exterior_roof_envelopes(groups, options)
if ~options.useExteriorRoofEnvelope || isempty(groups)
    return
end

for g = 1:numel(groups)
    clusters = cluster_polys(groups(g).polygons, options.roofClusterDistanceM);
    outPolys = {};
    for c = 1:numel(clusters)
        partPolys = groups(g).polygons(clusters{c});
        if numel(partPolys) == 1
            xy = trim_vertices(close_xy(partPolys{1}), options.maximumVertices);
        else
            xy = exterior_envelope_from_polygons(partPolys, options);
        end
        if size(xy,1) >= 4
            outPolys{end+1} = xy; %#ok<AGROW>
        end
    end
    groups(g).polygons = outPolys;
    groups(g).areaM2 = polygon_list_area(outPolys);
end
groups = groups([groups.areaM2] > 0);
end

function clusters = cluster_polys(polygons, maxGap)
n = numel(polygons);
clusters = {};
if n == 0
    return
end

parent = 1:n;
for i = 1:n
    for j = i+1:n
        if poly_gap(polygons{i}, polygons{j}) <= maxGap
            parent = union_parent(parent, i, j);
        end
    end
end

roots = arrayfun(@(x) find_parent(parent, x), 1:n);
uniqueRoots = unique(roots, 'stable');
for i = 1:numel(uniqueRoots)
    clusters{end+1} = find(roots == uniqueRoots(i)); %#ok<AGROW>
end
end

function parent = union_parent(parent, a, b)
ra = find_parent(parent, a);
rb = find_parent(parent, b);
if ra ~= rb
    parent(parent == rb) = ra;
end
end

function r = find_parent(parent, i)
r = i;
while parent(r) ~= r
    r = parent(r);
end
end

function d = poly_gap(a, b)
a = close_xy(a);
b = close_xy(b);
if size(a,1) < 4 || size(b,1) < 4
    d = inf;
    return
end

abox = [min(a(:,1)), max(a(:,1)), min(a(:,2)), max(a(:,2))];
bbox = [min(b(:,1)), max(b(:,1)), min(b(:,2)), max(b(:,2))];
dx = max([bbox(1) - abox(2), abox(1) - bbox(2), 0]);
dy = max([bbox(3) - abox(4), abox(3) - bbox(4), 0]);
d = hypot(dx, dy);
end

function areaM2 = polygon_list_area(polygons)
areaM2 = 0;
for i = 1:numel(polygons)
    xy = close_xy(polygons{i});
    if size(xy,1) >= 4
        areaM2 = areaM2 + abs(polyarea(xy(:,1), xy(:,2)));
    end
end
end

function groups = remove_contained_rooftop_furniture(groups, options)
if ~options.removeContainedRooftopFurniture || numel(groups) < 2
    return
end

areas = [groups.areaM2];
maxArea = max(areas, [], 'omitnan');
if ~isfinite(maxArea) || maxArea <= 0
    return
end

remove = false(size(groups));
for i = 1:numel(groups)
    if areas(i) > options.rooftopFurnitureMaxAreaFraction * maxArea
        continue
    end
    for j = 1:numel(groups)
        if i == j || areas(j) <= areas(i)
            continue
        end
        aboveHost = groups(i).zMean >= groups(j).zMean + options.rooftopFurnitureMinHeightAboveHostM;
        if aboveHost && roof_group_contained_in_group(groups(i), groups(j), options)
            remove(i) = true;
            break
        end
    end
end
groups = groups(~remove);
end

function groups = filter_small_roof_groups(groups, options)
if isempty(groups)
    return
end

areas = [groups.areaM2];
areaLimit = max(areas) * options.minimumGroupAreaFraction;
keep = areas >= areaLimit;

if options.preserveSeparatedSmallRoofGroups
    largeIdx = find(keep);
    for i = 1:numel(groups)
        if keep(i) || areas(i) < options.minimumRoofAreaM2
            continue
        end
        if isempty(largeIdx)
            heightSeparation = inf;
        else
            heightSeparation = min(abs(groups(i).zMean - [groups(largeIdx).zMean]));
        end
        if heightSeparation >= options.separatedSmallRoofMinHeightM
            keep(i) = true;
        end
    end
end

groups = groups(keep);
end

function contained = roof_group_contained_in_group(innerGroup, outerGroup, options)
contained = false;
if isempty(innerGroup.polygons) || isempty(outerGroup.polygons)
    return
end
contained = polygon_inside_or_near_polygon(innerGroup.polygons{1}, outerGroup.polygons{1}, options);
end

function inside = polygon_inside_or_near_polygon(inner, outer, options)
inside = false;
inner = close_xy(inner);
outer = close_xy(outer);
if size(inner,1) < 4 || size(outer,1) < 4
    return
end

testPts = inner(1:end-1,:);
pointInside = false(size(testPts,1), 1);
for i = 1:size(testPts,1)
    pointInside(i) = point_in_or_near_polygon(testPts(i,:), outer, options.containedRoofCentroidToleranceM);
end
if all(pointInside)
    inside = true;
    return
end

try
    innerShape = polyshape(inner(:,1), inner(:,2), 'Simplify', true);
    outerShape = polyshape(outer(:,1), outer(:,2), 'Simplify', true);
    innerArea = area(innerShape);
    if innerArea > eps
        overlapFraction = area(intersect(innerShape, outerShape)) / innerArea;
        inside = overlapFraction >= options.containedRoofOverlapFraction;
    end
catch
    inside = false;
end
end

function [shp, pieces, areaM2] = union_roof_polygons(polygons)
try
    shp = polyshape();
    for i = 1:numel(polygons)
        p = close_xy(polygons{i});
        if size(p,1) < 4
            continue
        end
        shp = union(shp, polyshape(p(:,1), p(:,2), 'Simplify', true));
    end
    shp = rmholes(shp);
    areaM2 = area(shp);
    [x, y] = boundary(shp);
    pieces = split_nan_boundaries(x, y);
    for i = 1:numel(pieces)
        pieces{i} = close_xy(pieces{i});
    end
catch ME
    persistent warned
    if isempty(warned)
        warning('PLATEAU:RoofUnionFailed', ...
            'Roof polygon union failed once (%s). Continuing with unmerged roof pieces.', ME.message);
        warned = true;
    end
    shp = [];
    pieces = {};
    areaM2 = 0;
    for i = 1:numel(polygons)
        p = close_xy(polygons{i});
        if size(p,1) < 4
            continue
        end
        pieces{end+1} = p; %#ok<AGROW>
        areaM2 = areaM2 + abs(polyarea(p(:,1), p(:,2)));
    end
end
end

function xy = exterior_envelope_from_polygons(polygons, options)
pts = [];
for i = 1:numel(polygons)
    p = close_xy(polygons{i});
    if size(p,1) >= 4
        pts = [pts; p(1:end-1,1:2)]; %#ok<AGROW>
    end
end
xy = exterior_envelope_from_points(pts, options);
end

function xy = exterior_envelope_from_points(pts, options)
pts = unique(round(pts, 3), 'rows');
if size(pts,1) < 3
    xy = zeros(0, 2);
    return
end
try
    idx = boundary(pts(:,1), pts(:,2), options.exteriorBoundaryShrinkFactor);
catch
    idx = convhull(pts(:,1), pts(:,2));
end
xy = close_xy(pts(idx,:));
xy = trim_vertices(xy, options.maximumVertices);
end

function pieces = split_nan_boundaries(x, y)
pieces = {};
if isempty(x)
    return
end
nanIdx = find(isnan(x) | isnan(y));
startIdx = 1;
breaks = [nanIdx(:).' numel(x)+1];
for b = 1:numel(breaks)
    stopIdx = breaks(b) - 1;
    if stopIdx >= startIdx
        xy = [x(startIdx:stopIdx), y(startIdx:stopIdx)];
        if size(xy,1) >= 3
            pieces{end+1} = close_xy(xy); %#ok<AGROW>
        end
    end
    startIdx = breaks(b) + 1;
end
end

function metrics = polygon_strip_metrics(xy)
xy = close_xy(xy);
areaXY = abs(polyarea(xy(:,1), xy(:,2)));
perimeter = polygon_perimeter(xy);
widthByPerimeter = 2 * areaXY / max(perimeter, eps);
[aspectRatio, minExtent] = polygon_pca_aspect(xy);
compactness = 4 * pi * areaXY / max(perimeter^2, eps);
metrics = struct('area', areaXY, 'width', min(widthByPerimeter, minExtent), ...
    'aspect', aspectRatio, 'compactness', compactness);
end

function p = polygon_perimeter(xy)
xy = close_xy(xy);
if size(xy,1) < 2
    p = 0;
    return
end
d = diff(xy, 1, 1);
p = sum(sqrt(sum(d.^2, 2)), 'omitnan');
end

function [aspectRatio, minExtent] = polygon_pca_aspect(xy)
pts = xy(1:end-1,:);
if size(pts,1) < 3
    aspectRatio = 1;
    minExtent = 0;
    return
end
centered = pts - mean(pts, 1, 'omitnan');
C = (centered.' * centered) ./ max(size(centered,1)-1, 1);
[V, D] = eig(C);
[~, order] = sort(diag(D), 'descend');
V = V(:, order);
rot = centered * V;
extent = max(rot, [], 1) - min(rot, [], 1);
minExtent = min(extent);
maxExtent = max(extent);
aspectRatio = maxExtent / max(minExtent, eps);
end

function c = polygon_centroid_xy(xy)
xy = close_xy(xy);
x = xy(:,1);
y = xy(:,2);
a = 0;
cx = 0;
cy = 0;
for i = 1:numel(x)-1
    crossTerm = x(i)*y(i+1) - x(i+1)*y(i);
    a = a + crossTerm;
    cx = cx + (x(i) + x(i+1)) * crossTerm;
    cy = cy + (y(i) + y(i+1)) * crossTerm;
end
a = 0.5 * a;
if abs(a) < eps
    c = mean(xy(1:end-1,:), 1, 'omitnan');
else
    c = [cx, cy] / (6 * a);
end
end

function tf = point_in_or_near_polygon(pt, poly, tol)
poly = close_xy(poly);
[in, on] = inpolygon(pt(1), pt(2), poly(:,1), poly(:,2));
tf = in || on;
if ~tf && tol > 0
    tf = point_polygon_distance(pt, poly) <= tol;
end
end

function d = point_polygon_distance(pt, poly)
poly = close_xy(poly);
d = inf;
for i = 1:size(poly,1)-1
    d = min(d, point_segment_distance(pt, poly(i,:), poly(i+1,:)));
end
end

function d = point_segment_distance(pt, a, b)
ab = b - a;
den = dot(ab, ab);
if den <= eps
    d = norm(pt - a);
    return
end
t = max(0, min(1, dot(pt - a, ab) / den));
proj = a + t * ab;
d = norm(pt - proj);
end

function xy = trim_vertices(xy, maxVertices)
xy = close_xy(xy);
if size(xy,1) <= maxVertices + 1
    return
end
openRing = xy(1:end-1,:);
idx = unique(round(linspace(1, size(openRing,1), maxVertices)), 'stable');
xy = close_xy(openRing(idx,:));
end

function nodes = find_nodes_by_name(doc, wantedName)
allNodes = doc.getElementsByTagName('*');
nodes = {};
for i = 0:allNodes.getLength-1
    node = allNodes.item(i);
    if strcmp(local_name(node), wantedName)
        nodes{end+1} = node; %#ok<AGROW>
    end
end
end

function name = local_name(node)
name = char(node.getLocalName);
if isempty(name)
    name = char(node.getNodeName);
    parts = strsplit(name, ':');
    name = parts{end};
end
end

function polygons = parse_kml_polygons(placemarkNode)
polygonNodes = find_child_nodes_by_name(placemarkNode, 'Polygon');
polygons = {};
for i = 1:numel(polygonNodes)
    coordsNode = first_child_node_by_name(polygonNodes{i}, 'coordinates');
    if isempty(coordsNode)
        continue
    end
    llh = parse_coordinate_text(char(coordsNode.getTextContent));
    if size(llh,1) >= 4 && all(isfinite(llh(:)))
        polygons{end+1} = close_ring(llh); %#ok<AGROW>
    end
end
end

function polygons = parse_kml_polygons_from_text(placemarkText)
polygonBlocks = regexp(char(placemarkText), '<Polygon[\s\S]*?</Polygon>', 'match');
polygons = {};
for i = 1:numel(polygonBlocks)
    tokens = regexp(polygonBlocks{i}, '<coordinates[^>]*>([\s\S]*?)</coordinates>', 'tokens', 'once');
    if isempty(tokens)
        continue
    end
    llh = parse_coordinate_text(tokens{1});
    if size(llh,1) >= 4 && all(isfinite(llh(:)))
        polygons{end+1} = close_ring(llh); %#ok<AGROW>
    end
end
end

function nodes = find_child_nodes_by_name(parentNode, wantedName)
allNodes = parentNode.getElementsByTagName('*');
nodes = {};
for i = 0:allNodes.getLength-1
    node = allNodes.item(i);
    if strcmp(local_name(node), wantedName)
        nodes{end+1} = node; %#ok<AGROW>
    end
end
end

function node = first_child_node_by_name(parentNode, wantedName)
nodes = find_child_nodes_by_name(parentNode, wantedName);
if isempty(nodes)
    node = [];
else
    node = nodes{1};
end
end

function llh = parse_coordinate_text(txt)
tokens = regexp(strtrim(txt), '\s+', 'split');
llh = zeros(0, 3);
for i = 1:numel(tokens)
    part = strsplit(tokens{i}, ',');
    if numel(part) < 2
        continue
    end
    lon = str2double(part{1});
    lat = str2double(part{2});
    if numel(part) >= 3
        h = str2double(part{3});
    else
        h = 0;
    end
    llh(end+1,:) = [lat, lon, h]; %#ok<AGROW>
end
end

function write_roof_kml(records, kmlFile, docName, sourceFile)
fid = open_roof_kml_writer(kmlFile, docName, sourceFile);
cleanup = onCleanup(@() close_open_file(fid));
write_roof_kml_records(fid, records);
close_roof_kml_writer(fid);
clear cleanup
end

function fid = open_roof_kml_writer(kmlFile, docName, sourceFile)
outDir = fileparts(kmlFile);
if ~isempty(outDir) && ~isfolder(outDir)
    mkdir(outDir);
end
fid = fopen(kmlFile, 'w');
if fid < 0
    error('Cannot write KML file: %s', kmlFile);
end

fprintf(fid, '<?xml version="1.0" encoding="UTF-8"?>\n');
fprintf(fid, '<kml xmlns="http://www.opengis.net/kml/2.2">\n');
fprintf(fid, '<Document>\n');
fprintf(fid, '<name>%s</name>\n', xml_escape(docName));
fprintf(fid, '<ExtendedData>\n');
[~, sourceName, sourceExt] = fileparts(char(sourceFile));
sourceLabel = [sourceName sourceExt];
fprintf(fid, '<Data name="source_kml"><value>%s</value></Data>\n', xml_escape(sourceLabel));
fprintf(fid, '<Data name="converter"><value>reduce_plateau_kml_to_roof_envelopes</value></Data>\n');
fprintf(fid, '</ExtendedData>\n');
end

function write_roof_kml_records(fid, records)
for i = 1:numel(records)
    llh = close_ring(records(i).llh);
    if size(llh,1) < 4 || any(~isfinite(llh(:)))
        continue
    end
    fprintf(fid, '<Placemark>\n');
    fprintf(fid, '<name>%s</name>\n', xml_escape(records(i).name));
    fprintf(fid, '<ExtendedData>\n');
    fprintf(fid, '<Data name="role"><value>%s</value></Data>\n', records(i).role);
    fprintf(fid, '<Data name="source_placemark_index"><value>%d</value></Data>\n', records(i).buildingIndex);
    fprintf(fid, '<Data name="roof_index"><value>%d</value></Data>\n', records(i).roofIndex);
    fprintf(fid, '<Data name="height_m"><value>%.3f</value></Data>\n', records(i).height);
    fprintf(fid, '<Data name="base_height_m"><value>%.3f</value></Data>\n', records(i).baseHeight);
    fprintf(fid, '</ExtendedData>\n');
    fprintf(fid, '<Polygon>\n');
    fprintf(fid, '<extrude>1</extrude>\n');
    fprintf(fid, '<altitudeMode>absolute</altitudeMode>\n');
    fprintf(fid, '<outerBoundaryIs><LinearRing><coordinates>\n');
    for j = 1:size(llh,1)
        fprintf(fid, '%.12f,%.12f,%.3f\n', llh(j,2), llh(j,1), llh(j,3));
    end
    fprintf(fid, '</coordinates></LinearRing></outerBoundaryIs>\n');
    fprintf(fid, '</Polygon>\n');
    fprintf(fid, '</Placemark>\n');
end
end

function close_roof_kml_writer(fid)
if fid < 0
    return
end
try
    openFile = fopen(fid);
    if isempty(openFile)
        return
    end
catch
    return
end
fprintf(fid, '</Document>\n');
fprintf(fid, '</kml>\n');
fclose(fid);
end

function close_open_file(fid)
if fid > 0
    try
        openFile = fopen(fid);
        if isempty(openFile)
            return
        end
    catch
        return
    end
    fclose(fid);
end
end

function [centroidLLH, centroidXY, lat0, lon0] = local_origin(llh)
lat0 = mean(llh(:,1), 'omitnan');
lon0 = mean(llh(:,2), 'omitnan');
centroidLLH = [lat0, lon0, mean(llh(:,3), 'omitnan')];
centroidXY = [0, 0];
end

function xyz = llh_to_local_m(llh, lat0, lon0)
earthRadiusM = 6378137.0;
x = deg2rad(llh(:,2) - lon0) .* earthRadiusM .* cosd(lat0);
y = deg2rad(llh(:,1) - lat0) .* earthRadiusM;
z = llh(:,3);
xyz = [x, y, z];
end

function llh = local_xyz_to_llh(xyz, lat0, lon0)
earthRadiusM = 6378137.0;
lat = lat0 + rad2deg(xyz(:,2) ./ earthRadiusM);
lon = lon0 + rad2deg(xyz(:,1) ./ (earthRadiusM .* cosd(lat0)));
llh = [lat, lon, xyz(:,3)];
llh = close_ring(llh);
end

function [areaValue, normal] = polygon_area_normal(xyz)
xyz = close_xyz(xyz);
if size(xyz,1) < 4
    areaValue = 0;
    normal = [0 0 0];
    return
end

n = [0 0 0];
for i = 1:size(xyz,1)-1
    p1 = xyz(i,:);
    p2 = xyz(i+1,:);
    n = n + cross(p1, p2);
end
areaValue = 0.5 * norm(n);
if norm(n) > eps
    normal = n ./ norm(n);
else
    normal = [0 0 0];
end
end

function p = percentile(x, pctl)
x = sort(x(isfinite(x)));
if isempty(x)
    p = NaN;
    return
end
q = 1 + (numel(x) - 1) * pctl / 100;
lo = floor(q);
hi = ceil(q);
if lo == hi
    p = x(lo);
else
    p = x(lo) + (q - lo) * (x(hi) - x(lo));
end
end

function llh = close_ring(llh)
if isempty(llh)
    return
end
if any(llh(1,:) ~= llh(end,:))
    llh = [llh; llh(1,:)];
end
end

function xyz = close_xyz(xyz)
if isempty(xyz)
    return
end
if any(abs(xyz(1,:) - xyz(end,:)) > 1e-9)
    xyz = [xyz; xyz(1,:)];
end
end

function xy = close_xy(xy)
if isempty(xy)
    return
end
if any(abs(xy(1,:) - xy(end,:)) > 1e-9)
    xy = [xy; xy(1,:)];
end
end

function out = xml_escape(in)
out = char(in);
out = strrep(out, '&', '&amp;');
out = strrep(out, '<', '&lt;');
out = strrep(out, '>', '&gt;');
out = strrep(out, '"', '&quot;');
out = strrep(out, '''', '&apos;');
end

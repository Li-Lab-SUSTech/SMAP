function recalibrateRender(inputFile, outputFile)
% Recompute a render bead calibration with SMAP arithmetic for both programs.
% From the SMAP-MLS-Debug root, use absolute paths to two distinct .mat files.
% Reads the original images again, including the camera metadata. Does not
% reuse fitted PSFs, transform matrices or localization results from inputFile.
assert(isfile(inputFile) && ~isfile(outputFile) && endsWith(outputFile,'.mat'), ...
    'Provide an existing render calibration and a new .mat output path.');
root=fileparts(mfilename('fullpath'));
oldPath=path;
restore=onCleanup(@() path(oldPath));
addpath(root,fullfile(root,'plugins'),fullfile(root,'plugins','shared'));
addpath(genpath(fullfile(root,'shared')),genpath(fullfile(root,'fit3Dcspline')));
addpath(fullfile(root,'shared','mexfiles'),'-begin');
fields=who('-file',inputFile);
dual=ismember('parameters_g',fields);
if dual
    source=load(inputFile,'parameters_g');
    params=source.parameters_g;
    assert(params.makeT,'An existing external transform must be applied in the calibration GUI.');
else
    source=load(inputFile,'param');
    params=source.param;
end
keys={'filelist','dz','z0focus','modality','PSF2D','zcorr','ROIxy','ROIz', ...
    'smoothxy','smoothz','filtersize','zcorrframes','mindistance','cutoffrel', ...
    'roimask','xrange','yrange','emmirror','makeT','Tmode','Tform','Tsplitpos', ...
    'settingsfile4pi','switchchannels','gaussrange','gaussroi','advancedoutput','mirror'};
p=struct;
for k=1:numel(keys)
    key=keys{k};
    if isfield(params,key)
        value=params.(key);
        if isnumeric(value), value=double(value); end
        p.(key)=value;
    end
end
p.filelist=cellstr(p.filelist);
assert(all(isfile(p.filelist)),'Some original bead files are unavailable.');
if isfield(params,'framerange') && ~isempty(params.framerange)
    p.framerange=double(params.framerange)+1;
end
P=interfaces.ParameterData;
P.loadGlobalSettings(fullfile(root,'settings','temp','globalsettings.txt'));
P.globalSettings.cameraSettingsFile.object=struct('Style','file','String',fullfile(root,'settings','cameras.mat'));
p.smappos.P=P;
p.smap=true;
p.isglobalfit=dual;
p.roi=cell(size(p.filelist));
p.pixelsize=cell(size(p.filelist));
p.zernikefit=struct('calculatezernike',false);
fig=figure('Visible','off');
cleanup=onCleanup(@() delete(fig));
p.status=uicontrol(fig,'Style','text');
if dual
    p.outputfile=outputFile;
    p.Tfile='';
    calibrate_globalworkflow(p);
else
    p.outputfile='';
    p.tabgroup=uitabgroup(fig);
    [SXY,beadpos,parameters]=calibrate3D_g(p);
    save(outputFile,'SXY','beadpos','parameters','-v7');
end
end

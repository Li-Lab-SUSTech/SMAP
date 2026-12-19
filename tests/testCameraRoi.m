function tests = testCameraRoi
% Run with runtests('tests/testCameraRoi.m') from the SMAP-MLS-Debug root.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
root = fileparts(fileparts(mfilename('fullpath')));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(root));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'shared'),'IncludingSubfolders',true));
testCase.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fullfile(root,'fit3Dcspline','private')));
end

function setup(testCase)
fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
image = fullfile(fixture.Folder,'beads.tif');
for frame = 1:3
    imwrite(repmat(uint16(100+frame),5,7),image,'WriteMode','append');
end
testCase.TestData.image = image;
testCase.TestData.cfg = fullfile(fixture.Folder,'metadata.cfg');
testCase.TestData.cameraFile = fullfile(fixture.Folder,'cameras.mat');
P = interfaces.ParameterData;
P.globalSettings.cameraSettingsFile.object = struct('Style','file','String',testCase.TestData.cameraFile);
testCase.TestData.P = P;
end

function writeCamera(testCase, mode)
cameras.ID = struct('name','RoiTestCamera','tag','model','value','RoiTestCamera');
cameras.state.defpar = {'select',''};
cameras.par = {
    'roi', mode, [13 19 7 5], 'ROI direct', '', 'str2num(X)';
    'Width', 'fix', 7, '', '', '';
    'Height', 'fix', 5, '', '', '';
    'numberOfFrames', 'fix', 3, '', '', '';
    'cam_pixelsize_um', 'fix', 0.1, '', '', '';
    'offset', 'fix', 100, '', '', ''};
save(testCase.TestData.cameraFile,'cameras','-v7.3');
end

function writeCfg(testCase, filename, width)
fid = fopen(testCase.TestData.cfg,'wt');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'[metadata]\nNumberOfFiles=1\nFilename1=%s\nmodel=RoiTestCamera\nROI direct=708 176 %d 5\n',filename,width);
end

function testSidecarOriginAtCalibrationAndFittingInputs(testCase)
writeCamera(testCase,'metadata');
writeCfg(testCase,'beads.tif',7);
p = struct('smap',true,'smappos',struct('P',testCase.TestData.P));
[stack,roi] = readbeadimages(testCase.TestData.image,p);
testCase.verifyEqual(double(roi),[708 176 7 5]);
testCase.verifySize(stack,[5 7 3]);
% A silent fallback reads the raw stack and omits the camera offset.
testCase.verifyEqual(sort(double(squeeze(stack(1,1,:)))),[1;2;3]);
loader = imageloaderAll(testCase.TestData.image,[],testCase.TestData.P);
cleanup = onCleanup(@() loader.close());
testCase.verifyEqual(double(loader.metadata.roi),[708 176 7 5]);
end

function testDefaultCameraLowercaseRoiTag(testCase)
writeCamera(testCase,'metadata');
file = testCase.TestData.cameraFile;
config = load(file,'cameras');
cameras = config.cameras;
cameras.ID = struct('name','Default','tag','select','value','');
cameras.par{1,4} = 'roi direct';
save(file,'cameras','-v7.3');
writeCfg(testCase,'beads.tif',7);
loader = imageloaderTifSimple(testCase.TestData.image,[],testCase.TestData.P);
cleanup = onCleanup(@() loader.close());
testCase.verifyEqual(double(loader.metadata.roi),[708 176 7 5]);
testCase.verifyEqual(loader.gettag('MoDeL'),'RoiTestCamera');
for tag = {'ROI direct','roi direct','Roi direct','rOi DiReCt'}
    testCase.verifyEqual(sscanf(loader.gettag(tag{1}),'%f').',[708 176 7 5]);
end
end

function testFixedCameraRoiOverridesSidecar(testCase)
writeCamera(testCase,'fix');
writeCfg(testCase,'beads.tif',7);
loader = imageloaderAll(testCase.TestData.image,[],testCase.TestData.P);
cleanup = onCleanup(@() loader.close());
testCase.verifyEqual(sscanf(loader.gettag('ROI direct'),'%f').',[708 176 7 5]);
testCase.verifyEqual(double(loader.metadata.roi),[13 19 7 5]);
end

function testUnrelatedOrWrongSizeSidecarDoesNotSupplyCameraTags(testCase)
for input = {{'other.tif',7},{'beads.tif',8}}
    args = input{1};
    writeCfg(testCase,args{:});
    loader = imageloaderTifSimple();
    loader.file = testCase.TestData.image;
    loader.reader = Tiff(loader.file,'r');
    cleanup = onCleanup(@() loader.close());
    testCase.verifyEmpty(loader.gettag('model'));
    testCase.verifyEqual(sscanf(loader.gettag('Roi direct'),'%f').',[0 0 7 5]);
    clear cleanup
end
end

function testTucamSegmentOrderAndCameraSettings(testCase)
writeCamera(testCase,'metadata');
a=load(testCase.TestData.cameraFile); cameras=a.cameras;
cameras.ID.tag='MoDeL';
cameras.par{1,4}='rOi DiReCt';
cameras.par(4,:)={'numberOfFrames','metadata',0,'FrAmEs DiReCt','','str2double(X)'};
save(testCase.TestData.cameraFile,'cameras');
first=testCase.TestData.image;
second=fullfile(fileparts(first),'part2.tif');
for frame=4:5
    imwrite(repmat(uint16(100+frame),5,7),second,'WriteMode','append');
end
cfg=fullfile(fileparts(first),'acquisition_metadata.cfg');
fid=fopen(cfg,'wt');
fprintf(fid,['[metadata]\nmodel=RoiTestCamera\nROI direct=708 176 7 5\nNumberOfFiles=2\n' ...
    'Filename1=beads.tif\nNumberOfFrames1=3\nFilename2=part2.tif\nNumberOfFrames2=2\n']);
fclose(fid);
loader=imageloaderAll(second,[],testCase.TestData.P);
cleanup=onCleanup(@() loader.close());
testCase.verifyClass(loader,'imageloaderTucam');
testCase.verifyEqual(double(loader.metadata.roi),[708 176 7 5]);
testCase.verifyEqual(loader.metadata.numberOfFrames,5);
% Sequential, repeated, skipped and rewound frames across both segments.
for i=[1 2 3 4 5 5 1 3 2 4 5]
    testCase.verifyEqual(loader.getimage(i),repmat(uint16(100+i),5,7));
end
testCase.verifyEmpty(loader.getimage(6));
end

function testNDTiffStackLegacy(testCase)
writeDefaultCamera(testCase);
file=fullfile(fileparts(testCase.TestData.image),'old_NDTiffStack.tif');
copyfile(testCase.TestData.image,file);
loader=imageloaderAll(file,[],testCase.TestData.P);
cleanup=onCleanup(@() loader.close());
testCase.verifyClass(loader,'imageloaderNDTiffLegacy');
testCase.verifyEqual(double(loader.gettag('frames direct')),3);
testCase.verifyEqual(loader.getimage(3),repmat(uint16(103),5,7));
end

function testNDTiffIndexTakesPrecedence(testCase)
writeDefaultCamera(testCase);
folder=fileparts(testCase.TestData.image);
name='indexed_NDTiffStack.tif';
file=fullfile(folder,name);
copyfile(testCase.TestData.image,file);
fid=fopen(file,'a','l'); fseek(fid,0,'eof'); start=ftell(fid);
fwrite(fid,repmat(uint16(205),5,7),'uint16'); md=ftell(fid); metadata='{"rOi":"708-176-7-5"}'; fwrite(fid,metadata,'char'); fclose(fid);
fid=fopen(fullfile(folder,'NDTiff.index'),'w','l');
axes='{"time":0}';
fwrite(fid,length(axes),'uint32'); fwrite(fid,axes,'char');
fwrite(fid,length(name),'uint32'); fwrite(fid,name,'char');
fwrite(fid,[start 7 5 1 0 md length(metadata) 0],'uint32'); fclose(fid);
loader=imageloaderAll(file,[],testCase.TestData.P);
cleanup=onCleanup(@() loader.close());
testCase.verifyClass(loader,'imageloaderNDTiff');
testCase.verifyEqual(sscanf(loader.gettag('rOi DIRECT'),'%f').',[708 176 7 5]);
testCase.verifyEqual(loader.getimage(1),repmat(uint16(205),5,7));
end

function writeDefaultCamera(testCase)
writeCamera(testCase,'fix');
a=load(testCase.TestData.cameraFile); cameras=a.cameras;
cameras.ID=struct('name','Default','tag','select','value','');
save(testCase.TestData.cameraFile,'cameras');
end

function testMatrixExport(testCase)
file=fullfile(fileparts(testCase.TestData.image),'calibration.mat');
placeholder=1; save(file,'placeholder');
saveCalibrationTransform(file,[]);
testCase.verifyEqual(who('-file',file),{'placeholder'});
t=interfaces.LocTransformN0;
t.info={struct('xrange',[10 20],'yrange',[30 45],'mirror',[0 0],'type','affine')};
t.transform2Target{1}=affine2d([1 0 0;0 1 0;7 12 1]);
saveCalibrationTransform(file,t);
a=load(file,'trans');
t2=interfaces.LocTransformN0;
t2.unpack_T_matrices(a.trans);
testCase.verifyEqual(t2.pack_T_matrices(),t.pack_T_matrices());
end

function testPlainSidecarDoesNotRequireTucamManifest(testCase)
writeCamera(testCase,'metadata');
fid = fopen(testCase.TestData.cfg,'wt');
fprintf(fid,'[metadata]\nmodel=RoiTestCamera\nROI direct=708 176 7 5\n');
fclose(fid);
loader = imageloaderAll(testCase.TestData.image,[],testCase.TestData.P);
cleanup = onCleanup(@() loader.close());
testCase.verifyFalse(isa(loader,'imageloaderTucam'));
testCase.verifyEqual(double(loader.metadata.roi),[708 176 7 5]);
end

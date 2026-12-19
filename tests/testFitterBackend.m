function tests = testFitterBackend
% Run with runtests('tests/testFitterBackend.m') from the repository root.
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
root = fileparts(fileparts(mfilename('fullpath')));
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fullfile(root,'shared'),'IncludingSubfolders',true));
testCase.assumeTrue(ispc,'These regressions cover the packaged Windows MEX backends.');
[x,y,z] = ndgrid(-7:7,-7:7,-4:4);
sigmaX = 1.2 + 0.025*(z-1).^2;
sigmaY = 1.2 + 0.025*(z+1).^2;
psf = exp(-x.^2./(2*sigmaX.^2)-y.^2./(2*sigmaY.^2))./(2*pi*sigmaX.*sigmaY);
coeff = single(Spline3D_interp(psf));
[xx,yy] = ndgrid(0:12,0:12);
images = zeros(13,13,3,'single');
centers = [6.2 5.8; 10.5 3.0; 3.0 10.5];
for k = 1:3
    images(:,:,k) = single(8 + 3000*exp(-((xx-centers(k,1)).^2+(yy-centers(k,2)).^2)/(2*1.4^2))/(2*pi*1.4^2));
end
testCase.TestData.coeff = coeff;
testCase.TestData.images = images;
end

function setup(~)
clear mleFit_LM mleFit_LM_global
end

function teardown(~)
clear mleFit_LM mleFit_LM_global
end

function testPackagedReferenceBackends(testCase)
pairs = {
    'GPUmleFit_LM_NoRestrict','GPUmleFit_LM_NoRestrict_legacy';
    'GPUmleFit_LM_MultiChannel','GPUmleFit_LM_MultiChannel_old';
    'CPUmleFit_LM','CPUmleFit_LM_legacy'};
for k = 1:size(pairs,1)
    testCase.verifyEqual(readBinary(which(pairs{k,1})),readBinary(which(pairs{k,2})), ...
        ['Reference backend changed: ' pairs{k,1}]);
end
end

function testGlobLocUsesSameWindowsBackends(testCase)
root = fileparts(fileparts(mfilename('fullpath')));
for name = {'GPUmleFit_LM_NoRestrict','GPUmleFit_LM_MultiChannel','CPUmleFit_LM','CPUmleFit_LM_MultiChannel'}
    binary = [name{1} '.mexw64'];
    testCase.verifyEqual(readBinary(fullfile(root,'shared','mexfiles',binary)), ...
        readBinary(fullfile(root,'fit3Dcspline','GlobLoc','private',binary)));
end
end

function testSingleGpuSplineMatchesReference(testCase)
requireGpu(testCase);
coeff = testCase.TestData.coeff;
images = testCase.TestData.images;
args = {images,5,50,coeff,0,1,single(size(coeff,3)/2)};
[expectedP,expectedC,expectedL] = GPUmleFit_LM_NoRestrict_legacy(args{:});
[P,C,L] = mleFit_LM(images,5,50,coeff,0,1,0);
testCase.verifyEqual(P,expectedP);
testCase.verifyEqual(C,expectedC);
testCase.verifyEqual(L,expectedL);
end

function testSingleGpuStaysLoadedBetweenBatches(testCase)
requireGpu(testCase);
images = testCase.TestData.images;
coeff = testCase.TestData.coeff;
for batch=1:3
    [P,~,L] = mleFit_LM(images,5,50,coeff,0,1,0);
    [~,loaded] = inmem;
    testCase.verifyTrue(ismember('GPUmleFit_LM_NoRestrict',loaded));
    if batch==1
        referenceP=P;
        referenceL=L;
    else
        testCase.verifyEqual(P,referenceP);
        testCase.verifyEqual(L,referenceL);
    end
end
end

function testDenseLocalMaxima(testCase)
for sz={[17 19],[18 20],[2 9]}
    image=zeros(sz{1},'single');
    image(2:2:end-1,2:2:end-1)=1;
    [y,x]=find(image);
    testCase.verifyEqual(maximumfindcall(image),[x y ones(numel(x),1)]);
end
end

function testStrictPeakOrderAndEdges(testCase)
image=zeros(8,9,'single');
image(1,1)=100; % borders are excluded
image(2,2)=99; % the border still suppresses this neighbour
image(6,2)=7;
image(3,4)=6;
image(5,4)=8;
image(4,7:8)=5; % ties are excluded
image(6,7)=NaN;
image(7,8)=10; % a comparison against NaN is false
expected=[2 6 7;4 3 6;4 5 8];
for k=1:10
    testCase.verifyEqual(maximumfindcall(image),expected);
end
testCase.verifyEqual(maximumfindcall(ones(3,5)),zeros(0,3));
image=zeros(3,5); image(2,[2 4])=[3 4];
testCase.verifyEqual(maximumfindcall(image),[2 2 3;4 2 4]);
end

function testDualGpuSplineMatchesReference(testCase)
requireGpu(testCase);
[images,coeff,shared,shift,dT,zstart] = dualInputs(testCase);
[expectedP,expectedC,expectedL] = GPUmleFit_LM_MultiChannel_old( ...
    images,int32(2),repmat(shared,1,3),int32(30),coeff,dT,0,1,zstart);
[P,C,L,color,second] = mleFit_LM_global(images,2,shared,30,coeff,shift,0,1,0);
testCase.verifyEqual(P,expectedP);
testCase.verifyEqual(C,expectedC);
testCase.verifyEqual(L,expectedL);
testCase.verifyEmpty(color);
testCase.verifyEmpty(second);
end

function testRepeatedDualFitsAfterMexClear(testCase)
requireGpu(testCase);
[images,coeff,shared,shift] = dualInputs(testCase);
[expectedP,expectedC,expectedL] = mleFit_LM_global(images,2,shared,30,coeff,shift,0,1,0);
for repeat = 1:12
    clear GPUmleFit_LM_MultiChannel CPUmleFit_LM_MultiChannel
    [P,C,L] = mleFit_LM_global(images,2,shared,30,coeff,shift,0,1,0);
    testCase.verifyEqual(P,expectedP);
    testCase.verifyEqual(C,expectedC);
    testCase.verifyEqual(L,expectedL);
end
end

function testSingleCpuFallback(testCase)
forceCpu(testCase,'GPUmleFit_LM_NoRestrict');
coeff = testCase.TestData.coeff;
images = testCase.TestData.images;
[expectedP,expectedC,expectedL] = CPUmleFit_LM_legacy(images,5,50,coeff,0,1,single(size(coeff,3)/2));
[P,C,L] = mleFit_LM(images,5,50,coeff,0,1,0);
testCase.verifyEqual(P,expectedP);
testCase.verifyEqual(C,expectedC);
testCase.verifyEqual(L,expectedL);
end

function testDualCpuFallback(testCase)
forceCpu(testCase,'GPUmleFit_LM_MultiChannel');
[images,coeff,shared,shift,dT,zstart] = dualInputs(testCase);
[expectedP,expectedC,expectedL] = CPUmleFit_LM_MultiChannel( ...
    images,int32(2),repmat(shared,1,3),int32(30),coeff,dT,0,1,zstart);
[P,C,L] = mleFit_LM_global(images,2,shared,30,coeff,shift,0,1,0);
testCase.verifyEqual(P,expectedP);
testCase.verifyEqual(C,expectedC);
testCase.verifyEqual(L,expectedL);
end

function requireGpu(testCase)
testCase.assumeTrue(gpuDeviceCount > 0,'A CUDA GPU is required for this comparison.');
end

function forceCpu(testCase,name)
fixture = testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
fid = fopen(fullfile(fixture.Folder,[name '.m']),'wt');
cleanup = onCleanup(@() fclose(fid));
fprintf(fid,'function varargout = %s(varargin)\nerror(''testFitterBackend:GpuUnavailable'',''Exercise CPU fallback.'');\nend\n',name);
clear cleanup
testCase.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fixture.Folder));
clear(name)
end

function [images,coeff,shared,shift,dT,zstart] = dualInputs(testCase)
images = cat(4,testCase.TestData.images,0.8*testCase.TestData.images);
coeff = cat(5,testCase.TestData.coeff,testCase.TestData.coeff);
shared = int32([1;1;1;0;0]);
shift = zeros(2,2,3,'single');
dT = zeros(5,4,3,'single');
dT(:,3:4,:) = 1;
zstart = repmat(single(size(coeff,3)/2),3,1);
end

function bytes = readBinary(file)
fid = fopen(file,'rb');
cleanup = onCleanup(@() fclose(fid));
bytes = fread(fid,Inf,'*uint8');
end

function testShiweiDualGpuMatchesReference(testCase)
requireGpu(testCase);
[images,coeff,shared]=dualInputs(testCase);
shared=repmat(shared,1,size(images,3));
shift=zeros(5,2,size(images,3),'single');
zstart=single(size(coeff,3)/2);
[expectedP,expectedC,expectedL]=GPUmleFit_LM_MultiChannel_noRestrict(images,shared,30,coeff,shift,zstart);
[P,C,L]=mleFit_LM_global(images,shared,30,coeff,shift,1,0);
testCase.verifyEqual(P,expectedP);
testCase.verifyEqual(C,expectedC);
testCase.verifyEqual(L,expectedL);
for repeat=1:8
    clear GPUmleFit_LM_MultiChannel_noRestrict
    [P,C,L]=mleFit_LM_global(images,shared,30,coeff,shift,1,0);
    testCase.verifyEqual(P,expectedP);
    testCase.verifyEqual(C,expectedC);
    testCase.verifyEqual(L,expectedL);
end
end

function testShiweiDualCpuFallback(testCase)
forceCpu(testCase,'GPUmleFit_LM_MultiChannel_noRestrict');
[images,coeff,shared]=dualInputs(testCase);
shared=repmat(shared,1,size(images,3));
shift=zeros(5,2,size(images,3),'single');
zstart=single(size(coeff,3)/2);
[expectedP,expectedC,expectedL]=CPUmleFit_LM_MultiChannel_shiwei(images,shared,30,coeff,shift,zstart);
[P,C,L]=mleFit_LM_global(images,shared,30,coeff,shift,1,0);
testCase.verifyEqual(P,expectedP);
testCase.verifyEqual(C,expectedC);
testCase.verifyEqual(L,expectedL);
end

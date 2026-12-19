function tests = testBeadBatchSize
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
root = fileparts(fileparts(mfilename('fullpath')));
testCase.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fullfile(root,'fit3Dcspline','private')));
end

function testStartAndMemoryLimit(testCase)
gib=2^30;
verifyEqual(testCase,beadBatchSize(0,[],[],[]),1);
verifyEqual(testCase,beadBatchSize(gib/2,[],[],[]),4);
verifyEqual(testCase,beadBatchSize(24*gib,[],[],[]),8);
verifyEqual(testCase,beadBatchSize(NaN,16,.1,16),8);
verifyEqual(testCase,beadBatchSize(24*gib,128,.1,128),192);
verifyEqual(testCase,beadBatchSize(64*gib,256,.1,256),256);
verifyEqual(testCase,beadBatchSize(gib/2,16,.1,16),4);
end

function testWindowsDualValidationLimit(testCase)
gib=2^30;
verifyEqual(testCase,beadBatchSize(3.2*gib,[],[],[],true),6);
verifyEqual(testCase,beadBatchSize(3.2*gib,6,.1,6,true),6);
verifyEqual(testCase,beadBatchSize(3.2*gib,6,.9,6,true),3);
verifyEqual(testCase,beadBatchSize(24*gib,8,.1,8,true),16);
verifyEqual(testCase,beadBatchSize(NaN,[],[],[],true),2);
verifyEqual(testCase,beadBatchSize(3.2*gib,8,.1,8,false),16);
end

function testTimingAndTail(testCase)
free=8*2^30;
verifyEqual(testCase,beadBatchSize(free,8,.1,8),16);
verifyEqual(testCase,beadBatchSize(free,32,.8,32),16);
verifyEqual(testCase,beadBatchSize(free,32,.1,1),32);
verifyEqual(testCase,beadBatchSize(free,1,1,1),1);
end

function testDualBatchPreservesShiftsAndSingletonTail(testCase)
% Mock the fit so this regression also runs without CUDA or the native MEX.
fixture=testCase.applyFixture(matlab.unittest.fixtures.TemporaryFolderFixture);
fid=fopen(fullfile(fixture.Folder,'mleFit_LM_global.m'),'wt');
cleanup=onCleanup(@() fclose(fid));
fprintf(fid,'%s\n', ...
    'function [P,C,L]=mleFit_LM_global(images,mode,shared,iterations,coeff,shifts,varargin)', ...
    'n=size(images,3);', ...
    'assert(mode==2 && iterations==150 && isequal(size(shared),[5 1]));', ...
    'assert(n==size(shifts,3) && size(images,4)==2);', ...
    'P=zeros(n,8); C=[];', ...
    'P(:,3)=reshape(images(1,1,:,1),[],1);', ...
    'P(:,4)=reshape(shifts(1,2,:),[],1);', ...
    'L=reshape(images(1,1,:,2),[],1);', ...
    'end');
clear cleanup
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(fixture.Folder));
fig=figure('Visible','off');
testCase.addTeardown(@() close(fig));
stack=repmat(reshape(1:18,1,1,9,1,2),17,17,1,1,1);
p=struct('isglobalfit',true,'z0',0,'dz',50);
result=testfit_spline(stack,{1,1},[3 5],p,{},axes(fig));
verifyEqual(testCase,result.z,(1:9)');
verifyEqual(testCase,result.phot,5*ones(9,1));
verifyEqual(testCase,result.LL,single((10:18)'));
end

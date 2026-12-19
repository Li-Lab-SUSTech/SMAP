function tests=testShiweiWorkflowCompatibility
% Regression coverage for saved settings and the first Run after fitting.
tests=functiontests(localfunctions);
end

function setupOnce(testCase)
root=fileparts(fileparts(mfilename('fullpath')));
for folder={root,fullfile(root,'plugins'),fullfile(root,'plugins','shared')}
    testCase.applyFixture(matlab.unittest.fixtures.PathFixture(folder{1}));
end
testCase.applyFixture(matlab.unittest.fixtures.PathFixture(...
    fullfile(root,'shared'),'IncludingSubfolders',true));
end

function setup(testCase)
fig=figure('Visible','off','Position',[0 0 550 350]);
testCase.addTeardown(@() delete(fig));
testCase.TestData.panel=uipanel(fig,'Units','pixels','Position',[0 0 550 350]);
f=tempname;
mkdir(f);
testCase.addTeardown(@() rmdir(f));
testCase.TestData.settingsDir=f;
end

function testSavedTwoItemSplineMenu(testCase)
P=interfaces.ParameterData;
fitter=WorkflowModules.Fitters.MLE_global_spline(testCase.TestData.panel,P);
fitter.makeGui;
fitter.initGui;
oldMode=struct('String',{{'PSF free','Spline'}},'Value',2);
fitter.setGuiParameters(struct('fitmode',oldMode));
actual=fitter.getSingleGuiParameter('fitmode');
testCase.verifyEqual(actual.selection,'Spline');
testCase.verifyEqual(actual.Value,5);
testCase.verifyEqual(char(fitter.guihandles.cal_3Dfile.Visible),'on');
end

function testIntensityFirstRunUsesShiweiRounding(testCase)
P=interfaces.ParameterData;
locData=interfaces.LocalizationData;
locData.attachPar(P);
locData.setPar('SettingsDirectory',testCase.TestData.settingsDir);
locData.setPar('numberOfLayers',1);
locData.setPar('group_mode',3);
locData.setPar('sr_layerson',1);
locData.setPar('sr_pos',[1000 1000]);
locData.setPar('sr_size',[1000 1000]);
intensity=10.^([2.05;3.05;50]*0.02);
pos=ones(3,1)*1000;
locData.loc=struct('xnm',pos,'ynm',pos,'frame',(1:3)', ...
    'phot1',intensity,'phot2',intensity,'channel',zeros(3,1));
locData.regroup;
plugin=Process.Assign2C.Intensity2ManyChannels(testCase.TestData.panel,P);
plugin.attachLocData(locData);
plugin.makeGui;
plugin.initGui;
plugin.guihandles.assignfield1.Value=find(strcmp(plugin.guihandles.assignfield1.String,'phot1'));
plugin.guihandles.assignfield2.Value=find(strcmp(plugin.guihandles.assignfield2.String,'phot2'));
plugin.guihandles.usegrouped.Value=0;
plugin.rois={struct('Position',0.02*[1.4 1.4;2.4 1.4;2.4 2.4;1.4 2.4])};
testCase.verifyEmpty(plugin.imparameters);
result=plugin.run(plugin.getAllParameters());
resultsFigure=ancestor(plugin.resultstabgroup,'figure');
testCase.addTeardown(@() delete(resultsFigure));
testCase.verifyEmpty(result);
testCase.verifyEqual(locData.loc.channel,[1;0;0]);
end

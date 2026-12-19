function saveCalibrationTransform(file,transformation)
% Export the additional MLS matrix representation when the model supports it.
if ~isa(transformation,'interfaces.LocTransformN0'), return; end
sets={transformation.transform2Reference,transformation.transform2Target, ...
      transformation.transformZ2Reference,transformation.transformZ2Target};
for k=1:numel(sets)
    if ~all(cellfun(@(t) isobject(t) && isprop(t,'T'),sets{k})), return; end
end
required={'xrange','yrange','mirror','type'};
if ~all(cellfun(@(i) isstruct(i) && all(isfield(i,required)),transformation.info)), return; end
trans=transformation.pack_T_matrices();
save(file,'trans','-append');
end

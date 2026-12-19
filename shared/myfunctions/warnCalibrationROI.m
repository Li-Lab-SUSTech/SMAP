function warnCalibrationROI(cal, camera)
% Compare acquisition coordinates when available, and always compare model ROI.
if numel(camera)~=4, return; end
camera=double(camera(:)');
for group={'parameters','parameters1','parameters2','parameters_g'}
    if ~isfield(cal,group{1}), continue; end
    p=cal.(group{1});
    for field={'roi','roi2'}
        key=field{1};
        if ~isfield(p,key), continue; end
        values=p.(key);
        if ~iscell(values)
            if ~isnumeric(values) || mod(numel(values),4)~=0, continue; end
            values=num2cell(reshape(values,[],4),2);
        end
        for k=1:numel(values)
            r=values{k};
            if isnumeric(r) && numel(r)==4 && ~isequal(double(r(:)'),camera)
                warning('SMAP:CalibrationROIMismatch', ...
                    'Calibration ROI mismatch: %s.%s=%s, camera=%s; using the camera ROI and the calibration as stored.', ...
                    group{1},key,mat2str(r),mat2str(camera));
                return
            end
        end
    end
end
end

function posbeads=testfit_spline(teststack,coeff,shiftxy, p,linepar,ax,useLegacyBackend)
if nargin<7
    useLegacyBackend=false;
end
if nargin<4
    linepar={};
elseif ~iscell(linepar)
    linepar={linepar};
end
roifit=17;
d=round((size(teststack,1)-roifit)/2);
range=d+1:d+roifit;

numstack=size(teststack,4);
t=tic;
% Query the active device without selecting or resetting a different GPU.
try
    device=gpuDevice;
    freeBytes=double(device.AvailableMemory);
catch
    device=[];
    freeBytes=NaN; % MEX can use CUDA without the Parallel Computing Toolbox.
end
windowsDual=ispc && p.isglobalfit;
batch=beadBatchSize(freeBytes,[],[],[],windowsDual);
fprintf('Bead validation: %.0f MiB free, initial batch %d planes\n',freeBytes/2^20,batch);

% The legacy Windows GPU MEX can stall even on one plane. Use the typed
% GPU fitter for validation, retaining the previous CPU path as a safeguard.
useLegacyCpu=false;
batches=0; maxPlanes=0; maxSeconds=0;
    for k=1:numstack
        if toc(t)>1
            p.status.String=['fitting test stacks: ' num2str(k/numstack,'%1.2f')];drawnow
            t=tic;
        end
        if isfield(p,'PSF2D') && p.PSF2D
            zst=min(round(size(teststack,3)*0.4),500/p.dz)*[-1 1];
        else
            zst=0;
        end
        fitmode=5;
        nfits=size(teststack,3);
        fitstack=reshape(single(teststack(range,range,:,k,:)),roifit,roifit,nfits,[]);
        coeffh(:,:,:,:,1)=single(coeff{1});
        iterations=150;
        
        if p.isglobalfit
            shared=int32([1 1 1 0 0]');
            dT=zeros(5,2,nfits,'single');
            dT(1,2,:)=shiftxy(k,2);
            dT(2,2,:)=shiftxy(k,1);
            coeffh(:,:,:,:,2)=single(coeff{2});
            zind=3;
            photind=4;
        else
            if max(fitstack(:))<10
                fitstack=fitstack*1000+1;
            end
            zind=5;
            photind=3;
        end

        first=1;
        while first<=nfits
            planes=first:min(first+batch-1,nfits);
            images=fitstack(:,:,planes,:);
            started=tic;
            if ~p.isglobalfit
                [params,~,likelihood]=mleFit_LM(images,fitmode,iterations,coeffh,0,1,zst);
            elseif useLegacyBackend && (~ispc || useLegacyCpu)
                sharedA=repmat(shared,1,numel(planes));
                [params,~,likelihood]=mleFit_LM_global(images,sharedA,iterations,coeffh,dT(:,:,planes),1,zst,useLegacyCpu);
            else
                % The typed wrapper replicates the shared flags itself.
                [params,~,likelihood]=mleFit_LM_global(images,2,shared,iterations,coeffh,dT(:,:,planes),[],1,zst);
            end
            elapsed=toc(started);
            batches=batches+1;
            maxPlanes=max(maxPlanes,numel(planes));
            maxSeconds=max(maxSeconds,elapsed);
            if first==1
                P=zeros(nfits,size(params,2),'like',params);
                LL=zeros(nfits,1,'like',likelihood);
            end
            P(planes,:)=params;
            LL(planes)=likelihood;
            first=planes(end)+1;
            if ~isempty(device)
                try
                    freeBytes=double(device.AvailableMemory);
                catch
                    device=[];
                    freeBytes=NaN;
                end
            end
            if p.isglobalfit && useLegacyBackend && ispc && ~useLegacyCpu && ...
                    (elapsed>1.5 || (numel(planes)==1 && elapsed>0.75))
                warning('SMAP:SlowBeadFit', ...
                    'Validation took %.2f s for %d planes. Using CPU for remaining validation batches.',elapsed,numel(planes));
                useLegacyCpu=true;
            end
            batch=beadBatchSize(freeBytes,batch,elapsed,numel(planes),windowsDual && ~useLegacyCpu);
        end

        z=(1:size(P,1))'-1;
        znm=(P(:,zind)-p.z0)*p.dz;
        plot(ax,z,znm,linepar{:})
        hold(ax,'on')
        xlabel(ax,'frame')
        ylabel(ax,'zfit (nm)')
        zs(:,k)=P(:,zind);
        posbeads.z(:,k)=P(:,zind);
        dn=ceil((size(fitstack,1)-1)/2);
        posbeads.x(:,k)=(P(:,2)-dn);
        posbeads.y(:,k)=(P(:,1)-dn);
        posbeads.frame(:,k)=1:length(z);
        posbeads.LL(:,k)=LL;
        posbeads.phot(:,k)=P(:,photind);

        if 0% imageslicer to test
            coord=P(:,[1 2 3 4 6]);
            coord2=coord;
            coord2(:,1)=coord2(:,1)+squeeze(dT(1,2,:));
            coord2(:,2)=coord2(:,2)+squeeze(dT(2,2,:));
            img1=renderPSF(coeff{1},coord,size(fitstack,1));
            img2=renderPSF(coeff{2},coord2,size(fitstack,1));
            imall=[fitstack(:,:,:,1),img1; fitstack(:,:,:,2),img2];
            res=[fitstack(:,:,:,1)-img1, 0*img1;fitstack(:,:,:,2)-img2,0*img2];
            ims(:,:,:,1)=imall;ims(:,:,:,2)=res;
            f=figure(105);
            imageslicer(ims,'Parent',f);
        end 
    end
fprintf('Bead validation: %d batches, largest %d planes, slowest %.3f s\n',batches,maxPlanes,maxSeconds);
end

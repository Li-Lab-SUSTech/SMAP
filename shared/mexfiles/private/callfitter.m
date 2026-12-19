function [P,CRLB,LogL]=callfitter(fitter,images,varargin)
% Windows MEX fitters accept complete batches, including per-ROI inputs.
if ispc || contains(func2str(fitter),'GPU')
    [P,CRLB,LogL]=fitter(images,varargin{:});
    return
end
nfits=size(images,3);
[p1,c1,ll1]=fitter(images(:,:,1,:),varargin{:});
P=zeros(nfits,size(p1,2));
CRLB=zeros(nfits,size(c1,2));
LogL=zeros(nfits,size(ll1,2));
P(1,:)=p1;
CRLB(1,:)=c1;
LogL(1,:)=ll1;
parfor k=2:nfits
    [p,c,ll]=fitter(images(:,:,k,:),varargin{:});
    P(k,:)=p;
    CRLB(k,:)=c;
    LogL(k,:)=ll;
end
end

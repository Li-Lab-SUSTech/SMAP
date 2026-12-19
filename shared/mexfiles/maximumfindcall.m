%NMS 2D block after  Neubeck and Gool, Algorithm 4

%reprogram in c: much faster hopefully. Now 7ms for 100x100
function maximaout=maximumfindcall(imin)
%maxima=[x,y,intensity]

% The packaged MEX writes all strict 8-neighbour maxima. Each 2-by-2
% block of interior pixels contains at most one, even on a dense image.
[rows,cols]=size(imin);
if rows<3 || cols<3
    maximaout=zeros(0,3);
    return
end
maxmax=floor((rows-1)/2)*floor((cols-1)/2);
maxima=maximumfind2(single(imin),uint32(maxmax));
f=find(maxima(:,1)==0,1,'first');
if ~isempty(f)
    maximaout=maxima(1:f-1,:);
else
    maximaout=maxima;
end

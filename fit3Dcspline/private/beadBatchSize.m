function batch=beadBatchSize(freeBytes,previous,elapsed,completed,windowsDual)
% GPU validation of 17x17 beads, 150 iterations. Memory sets a conservative
% concurrency limit, while actual kernel times account for GPU speed/load.
% Keep in sync with render/algorithm/mlefit/bead_batches.py.
if isfinite(freeBytes) && freeBytes>=0
    limit=max(1,min(256,floor(freeBytes/2^27))); % 8 planes per free GiB
else
    limit=8; % no GPU memory telemetry
end
% On Windows the 150-iteration dual fit can exceed two seconds on a
% display GPU even when there is ample free VRAM. Limit growth before
% the first slow batch, including when memory telemetry is unavailable.
if nargin>=5 && windowsDual
    limit=max(1,floor(limit/4));
end
if isempty(previous)
    batch=min(8,limit);
    return
end
batch=previous;
if elapsed>0.75
    batch=max(1,floor(completed/2));
elseif elapsed<0.30 && completed==previous
    % A short tail is not evidence that a full batch is fast.
    batch=previous*2;
end
batch=min(batch,limit);
end

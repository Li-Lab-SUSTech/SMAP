#include <mex.h>
#include <windows.h>
#include <cstring>
#include <string>
#include <vector>

// Diagnostic adapter: call the very same GPU DLL that render loads through
// ctypes. Inputs and outputs remain MATLAB column-major single arrays.
using SingleFit = void (*)(float*, int, int, float*, float*, float, int*, int*,
                           float*, float*, float*);
using DualFit = void (*)(float*, int, int*, int, float*, float*, float*, float*,
                         int*, int*, float*, float*, float*);

static const mxArray* requireSingle(const mxArray* value, const char* name) {
    if (mxGetClassID(value) != mxSINGLE_CLASS || mxIsComplex(value))
        mexErrMsgIdAndTxt("renderDllBridge:type", "%s must be a real single array", name);
    return value;
}

static int extent(const mxArray* value, int dimension) {
    return dimension < mxGetNumberOfDimensions(value)
        ? static_cast<int>(mxGetDimensions(value)[dimension]) : 1;
}

static float* floats(const mxArray* value) {
    return static_cast<float*>(mxGetData(value));
}

void mexFunction(int nlhs, mxArray* plhs[], int nrhs, const mxArray* prhs[]) {
    if (nlhs != 3 || nrhs < 2 || !mxIsChar(prhs[0]) || !mxIsChar(prhs[1]))
        mexErrMsgIdAndTxt("renderDllBridge:usage", "Expected [P,C,L]=bridge(mode,dllPath,...)");
    char* mode = mxArrayToString(prhs[0]);
    char* path = mxArrayToString(prhs[1]);
    if (!mode || !path) mexErrMsgIdAndTxt("renderDllBridge:usage", "Invalid mode or path");
    // MATLAB may call the fitter thousands of times during calibration.
    // Keep CUDA's runtime loaded for the lifetime of the MEX module.
    const bool dualMode = std::strcmp(mode, "dual") == 0;
    static HMODULE singleLibrary = nullptr, dualLibrary = nullptr;
    static std::string singlePath, dualPath;
    HMODULE& library = dualMode ? dualLibrary : singleLibrary;
    std::string& loadedPath = dualMode ? dualPath : singlePath;
    if (library && loadedPath != path)
        mexErrMsgIdAndTxt("renderDllBridge:load", "A different GPU DLL is already loaded");
    if (!library) {
        library = LoadLibraryA(path);
        loadedPath = path;
    }
    if (!library) mexErrMsgIdAndTxt("renderDllBridge:load", "Cannot load DLL: %s", path);

    if (std::strcmp(mode, "single") == 0) {
        if (nrhs != 8) mexErrMsgIdAndTxt("renderDllBridge:usage", "Single: mode,path,stack,type,iterations,coeff,varmap,initZ");
        const mxArray* stack = requireSingle(prhs[2], "stack");
        const mxArray* coeff = requireSingle(prhs[5], "coeff");
        const mxArray* varmap = requireSingle(prhs[6], "varmap");
        int type = static_cast<int>(mxGetScalar(prhs[3]));
        int count = extent(stack, 2);
        int parameters = type == 1 ? 4 : type == 4 ? 6 : 5;
        int dataSize[] = {extent(stack, 0), extent(stack, 1), count};
        int splineSize[] = {extent(coeff, 0), extent(coeff, 1), extent(coeff, 2)};
        if (dataSize[0] != dataSize[1] || count < 1)
            mexErrMsgIdAndTxt("renderDllBridge:shape", "Expected square nonempty ROI stack");
        plhs[0] = mxCreateNumericMatrix(count, parameters+1, mxSINGLE_CLASS, mxREAL);
        plhs[1] = mxCreateNumericMatrix(count, parameters, mxSINGLE_CLASS, mxREAL);
        plhs[2] = mxCreateNumericMatrix(count, 1, mxSINGLE_CLASS, mxREAL);
        auto fit = reinterpret_cast<SingleFit>(GetProcAddress(library, "GPUmleFit_LM"));
        if (!fit) mexErrMsgIdAndTxt("renderDllBridge:symbol", "GPUmleFit_LM is absent");
        fit(floats(stack), type, static_cast<int>(mxGetScalar(prhs[4])), floats(coeff),
            floats(varmap), static_cast<float>(mxGetScalar(prhs[7])), dataSize, splineSize,
            floats(plhs[0]), floats(plhs[1]), floats(plhs[2]));
    } else if (std::strcmp(mode, "dual") == 0) {
        if (nrhs != 10) mexErrMsgIdAndTxt("renderDllBridge:usage", "Dual: mode,path,stack,type,shared,iterations,coeff,dT,varmap,initZ");
        const mxArray* stack = requireSingle(prhs[2], "stack");
        const mxArray* coeff = requireSingle(prhs[6], "coeff");
        const mxArray* dT = requireSingle(prhs[7], "dT");
        const mxArray* varmap = requireSingle(prhs[8], "varmap");
        const mxArray* initZ = requireSingle(prhs[9], "initZ");
        int count = extent(stack, 2), channels = extent(stack, 3);
        if (mxGetClassID(prhs[4]) != mxINT32_CLASS || mxGetNumberOfElements(prhs[4]) != 5*count ||
            mxGetNumberOfElements(initZ) != count || channels < 2 ||
            mxGetNumberOfElements(dT) != static_cast<size_t>(10*channels*count))
            mexErrMsgIdAndTxt("renderDllBridge:shape", "Invalid shared, dT, or initZ shape");
        int* shared = static_cast<int*>(mxGetData(prhs[4]));
        int nParameters = 5*channels;
        for (int i=0; i<5; ++i) nParameters -= shared[i]*(channels-1);
        int dataSize[] = {extent(stack, 0), extent(stack, 1), count, channels};
        int splineSize[] = {extent(coeff, 0), extent(coeff, 1), extent(coeff, 2)};
        plhs[0] = mxCreateNumericMatrix(count, nParameters+1, mxSINGLE_CLASS, mxREAL);
        plhs[1] = mxCreateNumericMatrix(count, nParameters, mxSINGLE_CLASS, mxREAL);
        plhs[2] = mxCreateNumericMatrix(count, 1, mxSINGLE_CLASS, mxREAL);
        auto fit = reinterpret_cast<DualFit>(GetProcAddress(library, "GPUmleFit_MultiChannel"));
        if (!fit) mexErrMsgIdAndTxt("renderDllBridge:symbol", "GPUmleFit_MultiChannel is absent");
        fit(floats(stack), static_cast<int>(mxGetScalar(prhs[3])), shared,
            static_cast<int>(mxGetScalar(prhs[5])), floats(coeff), floats(dT), floats(varmap),
            floats(initZ), dataSize, splineSize, floats(plhs[0]), floats(plhs[1]), floats(plhs[2]));
    } else {
        mexErrMsgIdAndTxt("renderDllBridge:mode", "Mode must be single or dual");
    }
    mxFree(mode);
    mxFree(path);
}

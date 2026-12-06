#include <mex.h>
#define NOMINMAX
#include <windows.h>

#include <algorithm>
#include <filesystem>
#include <limits>
#include <string>
#include <vector>

#if !defined(MEX_CPU) || !defined(MEX_DUAL)
#error MEX_CPU and MEX_DUAL must be defined by the build script.
#endif

void mexFunction(int nlhs, mxArray* plhs[], int nrhs, const mxArray* prhs[]);

using SingleFit = void (*)(float*, int, int, float*, float*, float, int*, int*,
                           float*, float*, float*);
using DualFit = void (*)(float*, int, int*, int, float*, float*, float*, float*,
                         int*, int*, float*, float*, float*);

static int dimension(const mxArray* value, mwSize axis) {
    if (axis >= mxGetNumberOfDimensions(value)) return 1;
    const mwSize length = mxGetDimensions(value)[axis];
    if (length > static_cast<mwSize>(std::numeric_limits<int>::max()))
        mexErrMsgIdAndTxt("sharedDllMex:size", "An input dimension exceeds INT_MAX.");
    return static_cast<int>(length);
}

static float* singleData(const mxArray* value, const char* label) {
    if (mxGetClassID(value) != mxSINGLE_CLASS || mxIsComplex(value))
        mexErrMsgIdAndTxt("sharedDllMex:type", "%s must be a real single array.", label);
    return static_cast<float*>(mxGetData(value));
}

static std::filesystem::path libraryPath() {
    HMODULE module = nullptr;
    if (!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS |
                             GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
                             reinterpret_cast<LPCWSTR>(&mexFunction), &module))
        mexErrMsgIdAndTxt("sharedDllMex:path", "Cannot locate this MEX file.");
    std::vector<wchar_t> buffer(32768);
    const DWORD length = GetModuleFileNameW(module, buffer.data(),
                                             static_cast<DWORD>(buffer.size()));
    if (!length || length >= buffer.size())
        mexErrMsgIdAndTxt("sharedDllMex:path", "Cannot read this MEX file path.");
    const auto parent = std::filesystem::path(buffer.data()).parent_path();
    const auto fitRoot = parent.filename() == L"mexfiles"
        ? parent.parent_path().parent_path() / L"fit3Dcspline"
        : parent.filename() == L"Release"
            ? parent.parent_path().parent_path().parent_path().parent_path()
            : parent.parent_path().parent_path();
#if MEX_CPU
#if MEX_DUAL
    return fitRoot / L"lib" / L"dll" / L"CPUmleFit_LM_MultiChannel.dll";
#else
    return fitRoot / L"lib" / L"dll" / L"CPUmleFit_LM.dll";
#endif
#else
#if MEX_DUAL
    return fitRoot / L"lib" / L"dll" / L"GPUmleFit_LM_MultiChannel.dll";
#else
    return fitRoot / L"lib" / L"dll" / L"GPUmleFit_LM.dll";
#endif
#endif
}

static HMODULE fitterLibrary() {
    static HMODULE library = nullptr;
    if (!library) {
        const auto path = libraryPath();
        library = LoadLibraryW(path.c_str());
        if (!library)
            mexErrMsgIdAndTxt("sharedDllMex:load", "Cannot load fitter DLL (Win32 error %lu).",
                              GetLastError());
    }
    // Keep the CUDA runtime loaded throughout the MEX lifetime, including calibration loops.
    return library;
}

static void finish(int nlhs, mxArray* plhs[], mxArray* result[3]) {
    for (int i = 0; i < 3; ++i) {
        if (i < nlhs) plhs[i] = result[i];
        else mxDestroyArray(result[i]);
    }
}

void mexFunction(int nlhs, mxArray* plhs[], int nrhs, const mxArray* prhs[]) {
    if (nlhs > 3)
        mexErrMsgIdAndTxt("sharedDllMex:outputs", "At most three outputs are supported.");
#if MEX_DUAL
    if (nrhs < 6 || nrhs > 9)
        mexErrMsgIdAndTxt("sharedDllMex:inputs", "Expected 6 to 9 dual channel inputs.");
    float* stack = singleData(prhs[0], "stack");
    const int fitType = static_cast<int>(mxGetScalar(prhs[1]));
    if (fitType != 1 && fitType != 2)
        mexErrMsgIdAndTxt("sharedDllMex:mode", "Dual channel fit type must be 1 or 2.");
    const int count = dimension(prhs[0], 2);
    const int channels = dimension(prhs[0], 3);
    if (dimension(prhs[0], 0) != dimension(prhs[0], 1) || count < 1 || channels < 2)
        mexErrMsgIdAndTxt("sharedDllMex:shape", "Expected square, nonempty dual channel ROI stack.");
    // mleFit_LM_global can repmat an already expanded shared matrix during
    // calibration. The original MEX reads only the first five flags per ROI.
    if (mxGetClassID(prhs[2]) != mxINT32_CLASS || mxIsComplex(prhs[2]) ||
        mxGetNumberOfElements(prhs[2]) < static_cast<size_t>(5) * count)
        mexErrMsgIdAndTxt("sharedDllMex:shared", "shared must contain at least 5 int32 values per ROI.");
    int* shared = static_cast<int*>(mxGetData(prhs[2]));
    float* coeff = singleData(prhs[4], "coeff");
    float* shift = singleData(prhs[5], "dT");
    if (mxGetNumberOfElements(prhs[5]) != static_cast<size_t>(10) * channels * count)
        mexErrMsgIdAndTxt("sharedDllMex:shift", "dT must contain 10 values per channel and ROI.");
    int dataSize[] = {dimension(prhs[0], 0), dimension(prhs[0], 1), count, channels};
    int splineSize[] = {dimension(prhs[4], 0), dimension(prhs[4], 1), dimension(prhs[4], 2)};
    int parameters = 5 * channels;
    for (int i = 0; i < 5; ++i) parameters -= shared[i] * (channels - 1);
    if (parameters < 5 || parameters > 5 * channels)
        mexErrMsgIdAndTxt("sharedDllMex:shared", "Invalid shared parameter flags.");
    float zero = 0.0f;
    float* varmap = &zero;
    if (nrhs > 6 && mxGetNumberOfElements(prhs[6]) == mxGetNumberOfElements(prhs[0]))
        varmap = singleData(prhs[6], "varmap");
    std::vector<float> defaultZ(count, fitType == 2 ? splineSize[2] / 2.0f : 0.0f);
    float* initZ = defaultZ.data();
    if (nrhs > 8 && !mxIsEmpty(prhs[8])) {
        float* supplied = singleData(prhs[8], "initZ");
        if (mxGetNumberOfElements(prhs[8]) == 1)
            std::fill(defaultZ.begin(), defaultZ.end(), supplied[0]);
        else if (mxGetNumberOfElements(prhs[8]) == static_cast<size_t>(count))
            initZ = supplied;
        else
            mexErrMsgIdAndTxt("sharedDllMex:initZ", "initZ must be scalar or one value per ROI.");
    }
    mxArray* result[3] = {
        mxCreateNumericMatrix(count, parameters + 1, mxSINGLE_CLASS, mxREAL),
        mxCreateNumericMatrix(count, parameters, mxSINGLE_CLASS, mxREAL),
        mxCreateNumericMatrix(count, 1, mxSINGLE_CLASS, mxREAL)};
#if MEX_CPU
    const char* symbol = "CPUmleFit_MultiChannel";
#else
    const char* symbol = "GPUmleFit_MultiChannel";
#endif
    auto fit = reinterpret_cast<DualFit>(GetProcAddress(fitterLibrary(), symbol));
    if (!fit) mexErrMsgIdAndTxt("sharedDllMex:symbol", "Dual channel fitter export is missing.");
    fit(stack, fitType, shared, static_cast<int>(mxGetScalar(prhs[3])), coeff, shift,
        varmap, initZ, dataSize, splineSize,
        static_cast<float*>(mxGetData(result[0])),
        static_cast<float*>(mxGetData(result[1])),
        static_cast<float*>(mxGetData(result[2])));
    finish(nlhs, plhs, result);
#else
    if (nrhs < 2 || nrhs > 7)
        mexErrMsgIdAndTxt("sharedDllMex:inputs", "Expected 2 to 7 single channel inputs.");
    const int fitType = static_cast<int>(mxGetScalar(prhs[1]));
    if (fitType == 3) {
        // The shared DLLs have no Gaussian z implementation. Preserve this legacy branch.
#if MEX_CPU
        const char* legacy = "CPUmleFit_LM_legacy";
#else
        const char* legacy = "GPUmleFit_LM_NoRestrict_legacy";
#endif
        if (mexCallMATLAB(nlhs, plhs, nrhs, const_cast<mxArray**>(prhs), legacy))
            mexErrMsgIdAndTxt("sharedDllMex:legacy", "Legacy Gaussian z MEX call failed.");
        return;
    }
    if (fitType != 1 && fitType != 2 && fitType != 4 && fitType != 5)
        mexErrMsgIdAndTxt("sharedDllMex:mode", "Unsupported single channel fit type.");
    float* stack = singleData(prhs[0], "stack");
    const int count = dimension(prhs[0], 2);
    if (dimension(prhs[0], 0) != dimension(prhs[0], 1) || count < 1)
        mexErrMsgIdAndTxt("sharedDllMex:shape", "Expected square, nonempty single channel ROI stack.");
    const int iterations = nrhs > 2 ? static_cast<int>(mxGetScalar(prhs[2])) : 50;
    float defaultCoeff = 1.0f;
    float* coeff = &defaultCoeff;
    int splineSize[] = {0, 0, 0};
    if (nrhs > 3 && !mxIsEmpty(prhs[3])) {
        if (fitType == 5) {
            coeff = singleData(prhs[3], "coeff");
            splineSize[0] = dimension(prhs[3], 0);
            splineSize[1] = dimension(prhs[3], 1);
            splineSize[2] = dimension(prhs[3], 2);
        } else {
            defaultCoeff = static_cast<float>(mxGetScalar(prhs[3]));
        }
    } else if (fitType == 5) {
        mexErrMsgIdAndTxt("sharedDllMex:coeff", "Spline coefficients are required.");
    }
    float zero = 0.0f;
    float* varmap = &zero;
    if (nrhs > 4 && mxGetNumberOfElements(prhs[4]) == mxGetNumberOfElements(prhs[0]))
        varmap = singleData(prhs[4], "varmap");
    const float initZ = nrhs > 6 ? static_cast<float>(mxGetScalar(prhs[6])) : -1.0f;
    const int parameters = fitType == 1 ? 4 : fitType == 4 ? 6 : 5;
    int dataSize[] = {dimension(prhs[0], 0), dimension(prhs[0], 1), count};
    mxArray* result[3] = {
        mxCreateNumericMatrix(count, parameters + 1, mxSINGLE_CLASS, mxREAL),
        mxCreateNumericMatrix(count, parameters, mxSINGLE_CLASS, mxREAL),
        mxCreateNumericMatrix(count, 1, mxSINGLE_CLASS, mxREAL)};
#if MEX_CPU
    const char* symbol = "CPUmleFit_LM";
#else
    const char* symbol = "GPUmleFit_LM";
#endif
    auto fit = reinterpret_cast<SingleFit>(GetProcAddress(fitterLibrary(), symbol));
    if (!fit) mexErrMsgIdAndTxt("sharedDllMex:symbol", "Single channel fitter export is missing.");
    fit(stack, fitType, iterations, coeff, varmap, initZ, dataSize, splineSize,
        static_cast<float*>(mxGetData(result[0])),
        static_cast<float*>(mxGetData(result[1])),
        static_cast<float*>(mxGetData(result[2])));
    finish(nlhs, plhs, result);
#endif
}

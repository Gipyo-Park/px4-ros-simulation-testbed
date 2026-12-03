close all; clc; clear all;
% 커널과 파라미터 학습 방식 통합 비교: RBF와 Matérn 3/2 각각 세 방식.
% 독립 실행 스크립트: 기존 실험/비교 스크립트를 호출하거나 수정하지 않습니다.
% 같은 초기 DoE에서 시작하고 각 모델이 위험/좋은 영역의 UCB를 회차별 교대합니다.
% 추가 회차 1,3,5,...: 낮은 FCM/높은 XYZ. 2,4,6,...: 높은 FCM/낮은 XYZ.
% _original 배열을 읽고, XYZ를 사용자 threshold로 상한 처리해 학습·평가합니다.
% 아래 Original grid는 상한 처리 후 추가 보간·스무딩을 하지 않은 격자입니다.
% XYZ 그림의 색 범위는 xyzPlotLimits_m에서 조절합니다. 학습값과 UCB/RMSE 계산은 기존과 같습니다.
% MAE는 RMSE와 같은 격자의 예측 오차로 계산하며, 관측점 선택에 사용하지 않습니다.
% 회차별 그림 함수도 이 파일에 포함되어 별도의 그림 함수 파일이 필요하지 않습니다.

%% 1. 사용자 설정
experimentSettings = struct();
experimentSettings.matFile = "";              % 비어 있으면 GT MAT 선택 창
experimentSettings.windMinimum_mps = -20;
experimentSettings.windMaximum_mps = 20;
experimentSettings.windIncrement_mps = 1;
experimentSettings.initialDesignMethod = "LHS"; % Random / Sobol / LHS / Grid
experimentSettings.initialSampleCount = 41;
experimentSettings.maximumAdaptiveIterations = 100; % 50 / 100 / 150 등으로 변경
experimentSettings.randomSeed = 7;
experimentSettings.ucbKappa = 5;
experimentSettings.xyzErrorThreshold_m = 10; % XYZ가 이 값 이상이면 이 값으로 치환 (m)
experimentSettings.xyzPlotLimits_m = [0 10]; % 그림 표시 범위: cap/학습값과 별개
experimentSettings.figureVisible = 'on';
experimentSettings.resultsRoot = fullfile(fileparts(mfilename('fullpath')), 'surrogate_comparison_results');
experimentSettings.comparisonType = "combined_original_xyz_cap" + string(experimentSettings.xyzErrorThreshold_m) + "_alternating_ucb_scale";
experimentSettings.samplingPolicy = "Independent alternating risk/good UCB for each model";
% Methods to run. Default: Matern 3/2 with warm-start hyperparameter refit (used in the thesis).
% Set to "all" to compare all six RBF/Matern training variants.
experimentSettings.methodsToRun = "Matern 3-2 warm-start refit";

%% 2. GT와 같은 초기 DoE 준비
assert(exist('fitrgp','file') == 2 && exist('lhsdesign','file') == 2 ...
    && exist('sobolset','file') == 2, 'Statistics and Machine Learning Toolbox가 필요합니다.');
assert(exist('imgaussfilt','file') == 2, 'Image Processing Toolbox가 필요합니다.');
parameterSpace = define_parameter_space(experimentSettings);
[groundTruthDataset,experimentSettings.matFile] = load_ground_truth(experimentSettings.matFile,parameterSpace, ...
    experimentSettings.xyzErrorThreshold_m);
validateattributes(experimentSettings.initialSampleCount,{'numeric'}, ...
    {'scalar','integer','>=',3,'<=',parameterSpace.scenarioCount});
validateattributes(experimentSettings.maximumAdaptiveIterations,{'numeric'}, ...
    {'scalar','integer','nonnegative'});
validateattributes(experimentSettings.ucbKappa,{'numeric'},{'scalar','real','finite','nonnegative'});
experimentSettings.initialDesignMethod = string(validatestring(char(experimentSettings.initialDesignMethod), ...
    {'Random','Sobol','LHS','Grid'}));
rng(experimentSettings.randomSeed,'twister');
initialDesign = select_initial_samples(parameterSpace,experimentSettings.initialDesignMethod,experimentSettings.initialSampleCount);
initialTraining = observe_saved_simulation_results(groundTruthDataset,initialDesign.scenarioIndices,0, ...
    repmat("Initial DoE",experimentSettings.initialSampleCount,1));
initialRBFModels = train_gpr_models(initialTraining,"ardsquaredexponential");
fixedParameters = capture_model_parameters(initialRBFModels);
initialMaternModels = train_gpr_models(initialTraining,"ardmatern32");
fixedMaternParameters = capture_model_parameters(initialMaternModels);
% 1~3: RBF 세 방식, 4~6: Matérn 세 방식. 1/4, 2/5, 3/6은 같은 학습 방식의 커널 비교.
% 고정 조건은 각 커널이 같은 초기 관측에서 학습한 자기 파라미터를 유지합니다.
methods = ["RBF reset refit","RBF warm-start refit","RBF fixed initial parameters", ...
    "Matern 3-2 reset refit","Matern 3-2 warm-start refit","Matern 3-2 fixed initial parameters"];
if ~any(experimentSettings.methodsToRun=="all")
    assert(all(ismember(experimentSettings.methodsToRun,methods)),'Unknown method in methodsToRun.');
    methods = methods(ismember(methods,experimentSettings.methodsToRun));
end
resultsFolder = create_results_directory(experimentSettings);
experimentSettings.resultsFolder = resultsFolder;
fprintf('결과 저장 폴더: %s\n',resultsFolder);
comparisonResults = struct([]);

%% 3. 모델별 위험/좋은 영역 교대 UCB -> 선택한 GT 추가 -> 전체 예측/평가
for methodNumber = 1:numel(methods)
    trainingDataset = initialTraining;
    observedMask = false(parameterSpace.scenarioCount,1);
    observedMask(trainingDataset.ScenarioIndex) = true;
    adaptiveIteration = 0; learningHistory = struct([]); parameterHistory = table();
    newScenarioIndices = initialDesign.scenarioIndices;
    newSelectionReasons = repmat("Initial DoE",numel(newScenarioIndices),1);
    if startsWith(methods(methodNumber),"RBF")
        kernel = "ardsquaredexponential";
        gprModels = initialRBFModels;
        methodFixedParameters = fixedParameters;
    else
        kernel = "ardmatern32";
        gprModels = initialMaternModels;
        methodFixedParameters = fixedMaternParameters;
    end
    while true
        if adaptiveIteration==0 && ismember(methods(methodNumber), ...
                ["RBF reset refit","RBF warm-start refit","Matern 3-2 reset refit","Matern 3-2 warm-start refit"])
            startParameters=reset_start_parameters(trainingDataset);
        else
            [gprModels,startParameters]=train_comparison_method(trainingDataset,methods(methodNumber), ...
                kernel,gprModels,methodFixedParameters);
        end
        % 이전 방식의 모델/예측이나 전체 GT RMSE를 다음 위치 선택에 쓰지 않습니다.
        predictions = predict_parameter_space(gprModels,parameterSpace);
        accuracy = evaluate_prediction_accuracy(predictions,groundTruthDataset,observedMask);
        historyEntry = struct('iteration',adaptiveIteration, ...
            'sampleCount',height(trainingDataset),'trainingIndices',trainingDataset.ScenarioIndex, ...
            'newScenarioIndices',newScenarioIndices,'newSelectionReasons',newSelectionReasons, ...
            'predictions',predictions,'accuracy',accuracy);
        if adaptiveIteration==0
            learningHistory=historyEntry;
        else
            learningHistory(adaptiveIteration+1)=historyEntry;
        end
        parameterHistory = [parameterHistory; record_parameters(gprModels,startParameters,adaptiveIteration,height(trainingDataset))]; %#ok<AGROW>
        fprintf(['%s | iteration %3d | n=%4d | FCM RMSE=%.6f | XYZ RMSE=%.6f m' ...
            ' | FCM MAE=%.6f | XYZ MAE=%.6f m\n'], ...
            methods(methodNumber),adaptiveIteration,height(trainingDataset),accuracy.fcmRMSE_all,accuracy.xyzRMSE_all_m, ...
            accuracy.fcmMAE_all,accuracy.xyzMAE_all_m);
        [shouldStop,stopReason] = check_stopping_criterion(adaptiveIteration,experimentSettings.maximumAdaptiveIterations,observedMask);
        if shouldStop, break; end
        [newScenarioIndices,newSelectionReasons] = adaptive_sampling(predictions,observedMask, ...
            experimentSettings.ucbKappa,adaptiveIteration+1);
        assert(~any(observedMask(newScenarioIndices)) && numel(unique(newScenarioIndices))==numel(newScenarioIndices));
        trainingDataset = [trainingDataset; observe_saved_simulation_results(groundTruthDataset,newScenarioIndices, ...
            adaptiveIteration+1,newSelectionReasons)]; %#ok<AGROW>
        observedMask(newScenarioIndices) = true;
        adaptiveIteration = adaptiveIteration+1;
    end
    predictionMaps = reshape_prediction_maps(predictions,parameterSpace.gridSize);
    learningSummary = summarize_learning_history(learningHistory);
    samplingHistory = trainingDataset(:,{'ObservationIteration','ScenarioIndex','WindX_mps','WindY_mps','SelectionReason'});
    methodResult = struct('method',methods(methodNumber),'trainingDataset',trainingDataset, ...
        'gprModels',gprModels,'predictionMaps',predictionMaps,'learningHistory',learningHistory, ...
        'learningSummary',learningSummary,'samplingHistory',samplingHistory, ...
        'parameterHistory',parameterHistory,'stopReason',stopReason);
    if methodNumber==1
        comparisonResults=methodResult;
    else
        comparisonResults(methodNumber)=methodResult;
    end
    methodFolder = fullfile(resultsFolder,sprintf('%02d_%s',methodNumber, ...
        regexprep(lower(char(methods(methodNumber))),'[^a-z0-9]+','_')));
    mkdir(methodFolder);
    writetable(learningSummary,fullfile(methodFolder,'learning_summary.csv'));
    writetable(trainingDataset,fullfile(methodFolder,'training_dataset.csv'));
    writetable(samplingHistory,fullfile(methodFolder,'sampling_history.csv'));
    writetable(parameterHistory,fullfile(methodFolder,'parameter_history.csv'));
    % 모델별 그림은 GT / iteration 0 / 실제 마지막 회차입니다.
    plotSettings=experimentSettings; plotSettings.comparisonLabel=methods(methodNumber)+" | alternating risk/good UCB";
    plot_legacy_comparisons(parameterSpace,groundTruthDataset,learningHistory,plotSettings);
    save_experiment_figures(methodFolder);
end

%% 4. 조건 간 비교 그림과 모든 모델/기록 저장
plot_comparison_history(comparisonResults,experimentSettings);
plot_mae_history(comparisonResults,experimentSettings);
plot_observed_locations(parameterSpace,comparisonResults,experimentSettings);
plot_parameter_history(comparisonResults,experimentSettings);
save_experiment_figures(resultsFolder);
comparisonSummary = summarize_comparison(comparisonResults);
disp(comparisonSummary);
writetable(comparisonSummary,fullfile(resultsFolder,'comparison_summary.csv'));
save(fullfile(resultsFolder,'results.mat'),'experimentSettings','parameterSpace','groundTruthDataset', ...
    'initialDesign','initialTraining','initialRBFModels','fixedParameters', ...
    'initialMaternModels','fixedMaternParameters','comparisonResults','comparisonSummary','-v7.3');
% 학습/그림 함수가 모두 포함된 이 실행 파일을 복사합니다. GT는 변경하지 않습니다.
copyfile([mfilename('fullpath') '.m'],fullfile(resultsFolder,[mfilename '.m']));
plot_sampling_evolution_scaled(fullfile(resultsFolder,'results.mat'),experimentSettings.xyzPlotLimits_m);
fprintf('완료: %s\n',resultsFolder);

%% ===================== 로컬 함수: 비교 모델과 파라미터 =====================
function parameters = capture_model_parameters(models)
    names = {'fcm','xyzError'};
    for k=1:numel(names)
        model=models.(names{k}); p=model.KernelInformation.KernelParameters(:);
        scale=model.PredictorScale(:);
        if isempty(scale), scale=ones(2,1); end
        % 표준화 공간의 길이를 물리적 m/s 길이로 변환. 커널 거리는 동일합니다.
        parameters.(names{k})=struct('kernelParametersPhysical',[p(1:2).*scale;p(3)], ...
            'sigma',model.Sigma,'beta',model.Beta);
    end
end

function models = fit_known_models(training,parameters,kernel)
    inputs=training{:,{'WindX_mps','WindY_mps'}};
    names={'fcm','xyzError'}; labels={'FCM','XYZError_m'};
    for k=1:numel(names)
        p=parameters.(names{k});
        % FitMethod=none: 파라미터 추정 없이, 누적 원본 GT를 조건으로 GP를 계산.
        % 물리 단위의 길이 척도를 사용하므로 Standardize=false가 같은 커널을 보존.
        model=fitrgp(inputs,training.(labels{k}),'KernelFunction',char(kernel), ...
            'KernelParameters',p.kernelParametersPhysical,'Sigma',p.sigma, ...
            'SigmaLowerBound',1e-6,'Beta',p.beta,'BasisFunction','constant', ...
            'Standardize',false,'FitMethod','none','PredictMethod','exact');
        % MATLAB의 log/exp 내부 변환에서 생기는 부동소수점 반올림만 허용합니다.
        assert(all(abs(model.KernelInformation.KernelParameters(:)-p.kernelParametersPhysical) ...
            <= 1e-12*max(abs(p.kernelParametersPhysical),eps)) ...
            && model.Sigma==p.sigma && isequal(model.Beta,p.beta), '고정 파라미터가 바뀌었습니다.');
        models.(names{k})=model;
    end
end

function start = reset_start_parameters(training)
    names={'fcm','xyzError'}; labels={'FCM','XYZError_m'};
    scale=std(training{:,{'WindX_mps','WindY_mps'}},0,1)'; scale(scale==0)=1;
    for k=1:2
        outputScale=max(std(training.(labels{k})),1e-3);
        start.(names{k})=struct('kernelParametersPhysical',[scale;outputScale], ...
            'sigma',max(outputScale/sqrt(2),1e-4));
    end
end

function records = record_parameters(models,start,iteration,sampleCount)
    parameters=capture_model_parameters(models); records=table();
    names={'fcm','xyzError'}; outputs=["FCM","XYZ error"];
    for k=1:2
        p=parameters.(names{k}); q=start.(names{k});
        records=[records;table(iteration,sampleCount,outputs(k), ...
            p.kernelParametersPhysical(1),p.kernelParametersPhysical(2),p.kernelParametersPhysical(3),p.sigma,p.beta, ...
            q.kernelParametersPhysical(1),q.kernelParametersPhysical(2),q.kernelParametersPhysical(3),q.sigma, ...
            'VariableNames',{'Iteration','SampleCount','Output','LengthX_mps','LengthY_mps','SignalStd','NoiseStd','ConstantMean', ...
            'StartLengthX_mps','StartLengthY_mps','StartSignalStd','StartNoiseStd'})]; %#ok<AGROW>
    end
end

function [models,start] = train_comparison_method(training,method,kernel,previousModels,fixedParameters)
    switch method
        case {"RBF reset refit","Matern 3-2 reset refit"}
            start=reset_start_parameters(training);
            models=train_gpr_models(training,kernel);
        case {"RBF warm-start refit","Matern 3-2 warm-start refit"}
            start=capture_model_parameters(previousModels);
            inputs=training{:,{'WindX_mps','WindY_mps'}};
            scale=std(inputs,0,1)'; scale(scale==0)=1;
            names={'fcm','xyzError'}; labels={'FCM','XYZError_m'};
            for k=1:2
                p=start.(names{k}); initial=p.kernelParametersPhysical;
                initial(1:2)=initial(1:2)./scale;
                % R2024a 최적화의 Sigma 초기값은 하한보다 0.001 이상 커야 합니다.
                start.(names{k}).sigma=max(p.sigma,0.00101);
                model=fitrgp(inputs,training.(labels{k}),'KernelFunction',char(kernel), ...
                    'KernelParameters',initial,'Sigma',start.(names{k}).sigma,'SigmaLowerBound',1e-6, ...
                    'BasisFunction','constant','Standardize',true,'FitMethod','exact','PredictMethod','exact');
                assert(max(abs(model.PredictorScale(:)-scale))<1e-10,'입력 표준화 길이 변환을 확인하세요.');
                % exact 학습의 Beta는 MATLAB이 해석적으로 다시 추정하므로 초기 Beta를 전달하지 않음.
                models.(names{k})=model;
            end
        case {"RBF fixed initial parameters","Matern 3-2 fixed initial parameters"}
            start=fixedParameters;
            models=fit_known_models(training,fixedParameters,kernel);
    end
end

function space = define_parameter_space(settings)
    validateattributes(settings.windIncrement_mps,{'numeric'},{'scalar','positive','finite'});
    validateattributes(settings.windMinimum_mps,{'numeric'},{'scalar','finite'});
    validateattributes(settings.windMaximum_mps,{'numeric'},{'scalar','finite'});
    intervalCount = (settings.windMaximum_mps-settings.windMinimum_mps)/settings.windIncrement_mps;
    assert(intervalCount >= 1 && abs(intervalCount-round(intervalCount)) < 1e-8, ...
        '바람 범위는 증가 간격으로 정확히 나누어져야 하며, 각 축에 최소 2개 값이 필요합니다.');
    values = settings.windMinimum_mps:settings.windIncrement_mps:settings.windMaximum_mps;
    [windXGrid,windYGrid] = ndgrid(values,values); % 행=Wind X, 열=Wind Y
    space = struct('windValues_mps',values,'gridSize',numel(values), ...
        'scenarioCount',numel(values)^2,'inputs_mps',[windXGrid(:),windYGrid(:)]);
    space.normalizedInputs = (space.inputs_mps-values(1))/(values(end)-values(1));
end

function [dataset,sourceFile] = load_ground_truth(sourceFile,space,xyzErrorThreshold_m)
    validateattributes(xyzErrorThreshold_m,{'numeric'},{'scalar','real','finite','nonnegative'});
    if strlength(sourceFile) == 0
        [name,folder] = uigetfile('*.mat','Ground truth MAT 파일 선택');
        assert(~isequal(name,0),'MAT 파일 선택이 취소되었습니다.');
        sourceFile = string(fullfile(folder,name));
    end
    assert(isfile(sourceFile),'MAT 파일을 찾을 수 없습니다: %s',sourceFile);
    loadPath = char(sourceFile);
    if ispc && numel(loadPath) >= 240
        % 구형 MATLAB HDF5 읽기의 Windows 장경로 문제를 짧은 경로로 회피.
        [folder,name,extension] = fileparts(loadPath);
        fileSystem = actxserver('Scripting.FileSystemObject');
        cleanupObject = onCleanup(@() delete(fileSystem));
        shortFolder = fileSystem.GetFolder(folder).ShortPath;
        loadPath = fileSystem.GetFile(fullfile(shortFolder,[name extension])).ShortPath;
    end
    fcmName = 'heatmap_mat_format_min_avg_array_FCM_saturated_original';
    errorName = 'heatmap_mat_format_max_avg_xyz_error_original';
    stored = load(loadPath,fcmName,errorName,'wind_lower','wind_upper','increment','cell_format');
    assert(isfield(stored,fcmName) && isfield(stored,errorName), ...
        'MAT 파일에 필요한 변수가 없습니다: %s / %s',fcmName,errorName);
    fcm = stored.(fcmName); xyzError = stored.(errorName);
    assert(isnumeric(fcm) && isnumeric(xyzError) && isreal(fcm) && isreal(xyzError), ...
        'FCM과 위치 오차는 실수형 숫자 배열이어야 합니다.');
    assert(isequal(size(fcm),[space.gridSize space.gridSize]) && isequal(size(xyzError),size(fcm)), ...
        '설정한 %dx%d 격자와 MAT 배열 크기가 다릅니다.',space.gridSize,space.gridSize);
    metadataNames = {'wind_lower','wind_upper','increment'};
    expectedValues = [space.windValues_mps(1),space.windValues_mps(end),diff(space.windValues_mps(1:2))];
    for k = 1:numel(metadataNames)
        if isfield(stored,metadataNames{k})
            assert(isscalar(stored.(metadataNames{k})) && ...
                abs(double(stored.(metadataNames{k}))-expectedValues(k)) < 1e-8, ...
                'MAT 파일의 %s와 설정한 바람 격자가 다릅니다.',metadataNames{k});
        end
    end
    invalid = find(~isfinite(fcm) | ~isfinite(xyzError));
    if ~isempty(invalid)
        [rows,columns] = ind2sub(size(fcm),invalid);
        disp(table(rows,columns,space.inputs_mps(invalid,1),space.inputs_mps(invalid,2), ...
            'VariableNames',{'MatrixRow','MatrixColumn','WindX_mps','WindY_mps'}));
        error('wind_surrogate:InvalidGroundTruth','NaN/Inf가 %d개 위치에 있습니다. 원본을 확인하세요.',numel(invalid));
    end
    if isfield(stored,'cell_format')
        assert(isequal(size(stored.cell_format),size(fcm)),'cell_format의 크기가 다릅니다.');
        for k = 1:space.scenarioCount
            coordinate = stored.cell_format{k};
            assert(isnumeric(coordinate) && numel(coordinate)==2 && ...
                all(abs(coordinate(:)'-space.inputs_mps(k,:)) < 1e-8), ...
                'cell_format의 %d번 위치가 행=Wind X, 열=Wind Y 규칙과 다릅니다.',k);
        end
    end
    % NaN/Inf와 격자를 먼저 검사한 뒤, XYZ 학습·평가 정답에 상한을 적용합니다.
    fprintf('XYZ threshold: %.6g m | 상한을 초과한 %d개 값을 치환합니다.\n', ...
        xyzErrorThreshold_m,nnz(xyzError > xyzErrorThreshold_m));
    xyzError = min(double(xyzError),double(xyzErrorThreshold_m));
    dataset = table((1:space.scenarioCount)',space.inputs_mps(:,1),space.inputs_mps(:,2), ...
        double(fcm(:)),double(xyzError(:)), ...
        'VariableNames',{'ScenarioIndex','WindX_mps','WindY_mps','FCM','XYZError_m'});
end

function design = select_initial_samples(space,method,sampleCount)
    description = string(method);
    switch method
        case "Random"
            indices = randperm(space.scenarioCount,sampleCount)';
        case "Sobol"
            sequence = scramble(sobolset(2),'MatousekAffineOwen');
            indices = project_design_to_grid(net(sequence,sampleCount),space);
        case "LHS"
            % 중앙점 LHS: n=격자 한 축 크기이면 각 행/열을 정확히 한 번 사용.
            continuousDesign = lhsdesign(sampleCount,2,'Smooth','off', ...
                'Criterion','maximin','Iterations',10);
            indices = project_design_to_grid(continuousDesign,space);
        case "Grid"
            sideCount = ceil(sqrt(sampleCount));
            gridLevels = round(linspace(1,space.gridSize,sideCount));
            [rows,columns] = ndgrid(gridLevels,gridLevels);
            candidates = unique(sub2ind([space.gridSize space.gridSize],rows(:),columns(:)));
            if numel(candidates) == sampleCount
                indices = candidates;
                description = sprintf('Grid: %dx%d',sideCount,sideCount);
            else
                % 후보 격자에서 가장 가까운 기존 선택점까지의 거리가 큰 점을 추가.
                points = space.normalizedInputs(candidates,:);
                chosen = false(numel(candidates),1);
                distanceToChosen = inf(numel(candidates),1);
                indices = zeros(sampleCount,1); next = 1;
                for k = 1:sampleCount
                    indices(k) = candidates(next); chosen(next) = true;
                    distanceToChosen = min(distanceToChosen,sum((points-points(next,:)).^2,2));
                    distanceToChosen(chosen) = -Inf;
                    [~,next] = max(distanceToChosen); % 동률: 후보의 선형 인덱스 순서
                end
                description = sprintf('Grid subset: %d -> %d',numel(candidates),sampleCount);
            end
        otherwise
            error('지원하지 않는 DoE 방법입니다: %s',method);
    end
    assert(numel(unique(indices))==sampleCount,'초기 DoE에 중복이 있습니다.');
    design = struct('method',string(method),'scenarioIndices',indices, ...
        'description',string(description),'discrepancySquared', ...
        centered_discrepancy_squared(space.normalizedInputs(indices,:)));
end

function indices = project_design_to_grid(unitPoints,space)
    occupied = false(space.scenarioCount,1);
    indices = zeros(size(unitPoints,1),1);
    for k = 1:size(unitPoints,1)
        gridCell = min(floor(unitPoints(k,:)*space.gridSize)+1,space.gridSize);
        candidate = sub2ind([space.gridSize space.gridSize],gridCell(1),gridCell(2));
        if occupied(candidate)
            distance = sum((space.normalizedInputs-unitPoints(k,:)).^2,2);
            distance(occupied) = Inf;
            [~,candidate] = min(distance);
        end
        indices(k) = candidate; occupied(candidate) = true;
    end
end

function discrepancy = centered_discrepancy_squared(points)
    % Centered L2 discrepancy의 제곱. scipy.stats.qmc.discrepancy(method='CD')와 같은 정의.
    % 대각항 포함, 제곱근 없음. 실제 격자 좌표를 [0,1]^d로 정규화한 뒤 계산.
    [sampleCount,dimension] = size(points);
    centeredDistance = abs(points-0.5);
    singleTerm = prod(1+0.5*centeredDistance-0.5*centeredDistance.^2,2);
    pairTerm = ones(sampleCount,sampleCount);
    for d = 1:dimension
        x = points(:,d); a = abs(x-0.5);
        pairTerm = pairTerm.*(1+0.5*a+0.5*a'-0.5*abs(x-x'));
    end
    discrepancy = max((13/12)^dimension-2*mean(singleTerm)+sum(pairTerm(:))/sampleCount^2,0);
end

function observations = observe_saved_simulation_results(groundTruth,indices,iteration,reasons)
    assert(numel(unique(indices))==numel(indices),'한 batch에 중복 위치가 있습니다.');
    observations = groundTruth(indices,:);
    observations.ObservationIteration = repmat(iteration,numel(indices),1);
    observations.SelectionReason = string(reasons(:));
end

function models = train_gpr_models(training,kernel)
    inputs = [training.WindX_mps,training.WindY_mps];
    models = struct('fcm',fit_output_gpr(inputs,training.FCM,kernel), ...
        'xyzError',fit_output_gpr(inputs,training.XYZError_m,kernel));
end

function model = fit_output_gpr(inputs,outputs,kernel)
    % 초기값만 관측 출력의 크기에 맞춤. Sigma/커널 파라미터는 학습으로 추정.
    outputScale = max(std(outputs),1e-3);
    model = fitrgp(inputs,outputs,'KernelFunction',char(kernel), ...
        'KernelParameters',[ones(2,1);outputScale], ...
        'BasisFunction','constant','Standardize',true, ...
        'Sigma',max(outputScale/sqrt(2),1e-4),'SigmaLowerBound',1e-6, ...
        'FitMethod','exact','PredictMethod','exact');
end

function prediction = predict_parameter_space(models,space)
    [fcmMean,fcmResponseStd] = predict(models.fcm,space.inputs_mps);
    [xyzMean,xyzResponseStd] = predict(models.xyzError,space.inputs_mps);
    prediction = struct('fcmMean',fcmMean,'xyzErrorMean_m',xyzMean, ...
        'fcmResponseStd',fcmResponseStd,'xyzErrorResponseStd_m',xyzResponseStd, ...
        'fcmLatentStd',sqrt(max(fcmResponseStd.^2-models.fcm.Sigma.^2,0)), ...
        'xyzErrorLatentStd_m',sqrt(max(xyzResponseStd.^2-models.xyzError.Sigma.^2,0)));
    assert(all(isfinite([fcmMean;xyzMean;prediction.fcmLatentStd;prediction.xyzErrorLatentStd_m])), ...
        'GPR 예측에 유한하지 않은 값이 있습니다.');
    % 유한성 검사 후 FCM의 물리적 범위를 적용. GPR 표준편차/XYZ 예측은 유지.
    prediction.fcmMean = min(max(fcmMean,0),1);
end

function maps = reshape_prediction_maps(prediction,gridSize)
    maps = struct(); names = fieldnames(prediction);
    for k = 1:numel(names)
        maps.(names{k}) = reshape(prediction.(names{k}),gridSize,gridSize);
    end
end

function accuracy = evaluate_prediction_accuracy(prediction,groundTruth,observedMask)
    % 전체 ground truth를 사용하는 유일한 모델 평가 단계. 선택 알고리즘에는 전달하지 않음.
    fcmResidual = prediction.fcmMean-groundTruth.FCM;
    xyzResidual = prediction.xyzErrorMean_m-groundTruth.XYZError_m;
    unseen = ~observedMask;
    accuracy = struct('fcmRMSE_all',sqrt(mean(fcmResidual.^2)), ...
        'xyzRMSE_all_m',sqrt(mean(xyzResidual.^2)), ...
        'fcmRMSE_unseen',NaN,'xyzRMSE_unseen_m',NaN, ...
        'maxFCMStd_unseen',NaN,'maxXYZStd_unseen_m',NaN, ...
        'fcmMAE_all',mean(abs(fcmResidual)),'xyzMAE_all_m',mean(abs(xyzResidual)), ...
        'fcmMAE_unseen',NaN,'xyzMAE_unseen_m',NaN);
    if any(unseen)
        accuracy.fcmRMSE_unseen = sqrt(mean(fcmResidual(unseen).^2));
        accuracy.xyzRMSE_unseen_m = sqrt(mean(xyzResidual(unseen).^2));
        accuracy.fcmMAE_unseen = mean(abs(fcmResidual(unseen)));
        accuracy.xyzMAE_unseen_m = mean(abs(xyzResidual(unseen)));
        accuracy.maxFCMStd_unseen = max(prediction.fcmLatentStd(unseen));
        accuracy.maxXYZStd_unseen_m = max(prediction.xyzErrorLatentStd_m(unseen));
    end
end

function [stop,reason] = check_stopping_criterion(iteration,maximumIterations,observedMask)
    stop = true;
    if all(observedMask), reason = "parameter_space_exhausted";
    elseif iteration >= maximumIterations, reason = "iteration_limit";
    else, stop = false; reason = "";
    end
    % 향후 구현: 학습 데이터만 이용한 K-fold CVE/LOOCVE 기반 SRI.
    % relativeChange = abs(CVE_t-CVE_previous)/max(CVE_previous,eps);
    % 두 출력에서 작은 상대 변화가 여러 회차 연속이면 종료하도록 검토.
    % 현재는 CVE를 계산하지 않으며, ground truth RMSE로 종료하지 않습니다.
end

function [indices,reasons] = adaptive_sampling(prediction,observedMask,kappa,nextIteration)
    % nextIteration은 지금 추가할 관측의 회차이며 1부터 시작합니다. 초기 DoE는 0회.
    % 홀수: 낮은 FCM/높은 XYZ, 짝수: 높은 FCM/낮은 XYZ. 모든 점수는 최대화합니다.
    % 각 점의 예측 평균과 잠재 표준편차만 사용합니다. GT로 영역을 미리 나누지 않습니다.
    available = ~observedMask;
    indices = zeros(0,1); reasons = strings(0,1);
    if ~any(available), return; end
    riskRound = mod(nextIteration,2)==1;
    if riskRound
        score = (1-prediction.fcmMean) + kappa*prediction.fcmLatentStd;
        fcmReason = "FCM risk UCB";
    else
        score = prediction.fcmMean + kappa*prediction.fcmLatentStd;
        fcmReason = "FCM good UCB";
    end
    score(~available) = -Inf;
    [~,fcmIndex] = max(score); % MATLAB max의 첫 인덱스로 동률 해결
    indices(end+1,1) = fcmIndex; reasons(end+1,1) = fcmReason;
    % 첫 점은 선택 목록에 유지하고, 두 번째 점의 후보에서만 제외합니다.
    available(fcmIndex) = false;
    if any(available)
        if riskRound
            score = prediction.xyzErrorMean_m + kappa*prediction.xyzErrorLatentStd_m;
            xyzReason = "XYZ error UCB";
        else
            score = -prediction.xyzErrorMean_m + kappa*prediction.xyzErrorLatentStd_m;
            xyzReason = "XYZ low error UCB";
        end
        score(~available) = -Inf;
        [~,xyzIndex] = max(score);
        indices(end+1,1) = xyzIndex; reasons(end+1,1) = xyzReason;
    end
end

function summary = summarize_learning_history(history)
    accuracy = [history.accuracy];
    summary = table([history.iteration]',[history.sampleCount]', ...
        [accuracy.fcmRMSE_all]',[accuracy.xyzRMSE_all_m]', ...
        [accuracy.fcmRMSE_unseen]',[accuracy.xyzRMSE_unseen_m]', ...
        [accuracy.maxFCMStd_unseen]',[accuracy.maxXYZStd_unseen_m]', ...
        [accuracy.fcmMAE_all]',[accuracy.xyzMAE_all_m]', ...
        [accuracy.fcmMAE_unseen]',[accuracy.xyzMAE_unseen_m]', ...
        'VariableNames',{'Iteration','SampleCount','FCM_RMSE_All','XYZ_RMSE_All_m', ...
        'FCM_RMSE_Unseen','XYZ_RMSE_Unseen_m','MaxFCMStd_Unseen','MaxXYZStd_Unseen_m', ...
        'FCM_MAE_All','XYZ_MAE_All_m','FCM_MAE_Unseen','XYZ_MAE_Unseen_m'});
end

function chart = draw_wind_heatmap(layout,tile,values,map,label,limits,palette)
    % 내림차순 축을 유지하면서, 배열도 두 축에서 뒤집어 실제 좌표를 일치시킴.
    descendingValues = values(end:-1:1);
    nexttile(layout,tile);
    chart = heatmap(descendingValues,descendingValues,map(end:-1:1,end:-1:1));
    chart.Layout.Tile = tile;
    chart.Title = label; chart.XLabel='Wind Y (m/s)'; chart.YLabel='Wind X (m/s)';
    chart.Colormap=palette; chart.ColorLimits=limits; chart.CellLabelColor='none';
    chart.GridVisible='off'; chart.FontSize=9;
    % 값의 대응 관계는 보존하고, 고해상도 그림의 과밀한 눈금 글자만 줄임.
    labelIndices = unique([1:ceil(numel(values)/8):numel(values),numel(values)]);
    labels = repmat({''},1,numel(values));
    labels(labelIndices) = cellstr(string(descendingValues(labelIndices)));
    chart.XDisplayLabels=labels; chart.YDisplayLabels=labels;
end

function display = prepare_legacy_display(space,fcm,xyzError)
    % plot_sim_results.m과 동일한 보간 좌표/방식과 필터 파라미터.
    [rowVec,colVec]=deal(space.windValues_mps);
    [WindY,WindX]=meshgrid(colVec,rowVec);
    fine=0.5;
    [rowF,colF]=deal(rowVec(1):fine:rowVec(end));
    [WYf,WXf]=meshgrid(colF,rowF);
    F_fcm=scatteredInterpolant(WindY(:),-WindX(:),fcm(:),'natural','linear');
    F_err=scatteredInterpolant(WindY(:),-WindX(:),xyzError(:),'natural','linear');
    Z_fine=F_fcm(WYf,-WXf); Err_fine=F_err(WYf,-WXf);
    filterSize=[7 7];
    display=struct('fineValues_mps',rowF,'windYFine',WYf,'windXFine',WXf, ...
        'fcmSmooth2D',min(max(imgaussfilt(Z_fine,6,'FilterSize',filterSize),0),1), ...
        'xyzSmooth2D_m',imgaussfilt(Err_fine,5,'FilterSize',filterSize), ...
        'fcmSmooth3D',min(max(imgaussfilt(Z_fine,5,'FilterSize',filterSize),0),1), ...
        'xyzSmooth3D_m',imgaussfilt(Err_fine,5,'FilterSize',filterSize));
end

function plot_legacy_comparisons(space,groundTruth,history,settings)
    truthFCM=reshape(groundTruth.FCM,space.gridSize,space.gridSize);
    truthXYZ=reshape(groundTruth.XYZError_m,space.gridSize,space.gridSize);
    stages=[1,numel(history)]; stages=unique(stages,'stable');
    displays=prepare_legacy_display(space,truthFCM,truthXYZ);
    labels="Ground truth";
    for k=stages
        maps=reshape_prediction_maps(history(k).predictions,space.gridSize);
        displays(end+1)=prepare_legacy_display(space,maps.fcmMean,maps.xyzErrorMean_m); %#ok<AGROW>
        labels(end+1)=sprintf('Iteration %d | n=%d',history(k).iteration,history(k).sampleCount); %#ok<AGROW>
    end
    fig=experiment_figure('Original GT / initial / final comparison',settings,[100 40 950 860]);
    layout=tiledlayout(fig,numel(displays),2,'TileSpacing','compact','Padding','compact');
    for row=1:numel(displays)
        if row==1
            fcm=truthFCM; xyz=truthXYZ;
        else
            maps=reshape_prediction_maps(history(stages(row-1)).predictions,space.gridSize);
            fcm=maps.fcmMean; xyz=maps.xyzErrorMean_m;
        end
        draw_wind_heatmap(layout,2*row-1,space.windValues_mps,fcm, ...
            char(labels(row)+" | FCM (Original grid)"),[0 1],flipud(jet(256)));
        draw_wind_heatmap(layout,2*row,space.windValues_mps,xyz, ...
            char(labels(row)+" | XYZ error (Original grid, m)"),settings.xyzPlotLimits_m,jet(256));
    end
    title(layout,{char(settings.comparisonLabel),'Original grid: no interpolation or smoothing | GT and GPR at the same locations'});
    fig=experiment_figure('Smoothed GT / initial / final comparison',settings,[100 40 950 860]);
    layout=tiledlayout(fig,numel(displays),2,'TileSpacing','compact','Padding','compact');
    for k=1:numel(displays)
        draw_wind_heatmap(layout,2*k-1,displays(k).fineValues_mps,displays(k).fcmSmooth2D, ...
            char(labels(k)+" | FCM smoothed (sigma=6)"),[0 1],flipud(jet(256)));
        draw_wind_heatmap(layout,2*k,displays(k).fineValues_mps,displays(k).xyzSmooth2D_m, ...
            char(labels(k)+" | XYZ smoothed (sigma=5, m)"),settings.xyzPlotLimits_m,jet(256));
    end
    title(layout,{char(settings.comparisonLabel),'Legacy display: fine=0.5, filter=[7 7]; RMSE uses the original grid'});
    fig=experiment_figure('3D GT / initial / final comparison',settings,[80 100 1450 480]);
    layout=tiledlayout(fig,1,numel(displays),'TileSpacing','compact','Padding','compact');
    for k=1:numel(displays)
        ax=nexttile(layout); d=displays(k);
        surf(ax,d.windYFine,d.windXFine,d.fcmSmooth3D,d.xyzSmooth3D_m, ...
            'EdgeColor','none','FaceColor','interp');
        colormap(ax,jet(256)); colorbar(ax); caxis(ax,settings.xyzPlotLimits_m);
        xlabel(ax,'Wind Y (m/s)'); ylabel(ax,'Wind X (m/s)'); zlabel(ax,'Smoothed FCM');
        title(ax,labels(k)); shading(ax,'interp'); zlim(ax,[0 1]);
        set(ax,'YDir','normal','XDir','reverse','YLim',space.windValues_mps([1 end])); view(ax,3);
    end
    title(layout,{char(settings.comparisonLabel),'Surface height: FCM | color: XYZ error (m) | both sigma=5'});
end

function folder = create_results_directory(settings)
    stamp=char(datetime('now','TimeZone','Asia/Seoul','Format','yyyyMMdd_HHmmss_SSS'));
    folder=fullfile(settings.resultsRoot,sprintf('%s_%s_%s_n%d_iter%d_seed%d',stamp, ...
        settings.comparisonType,settings.initialDesignMethod,settings.initialSampleCount, ...
        settings.maximumAdaptiveIterations,settings.randomSeed));
    assert(~isfolder(folder),'이미 같은 결과 폴더가 있습니다: %s',folder);
    mkdir(folder);
end

function fig = experiment_figure(name,settings,position)
    fig=figure('Name',name,'NumberTitle','off','Color','w','Visible',settings.figureVisible, ...
        'Position',position,'Tag','WindSurrogateComparison');
end

function save_experiment_figures(folder)
    figuresFolder=fullfile(folder,'figures'); mkdir(figuresFolder);
    figures=findall(groot,'Type','figure','Tag','WindSurrogateComparison');
    for k=1:numel(figures)
        fileName=regexprep(lower(figures(k).Name),'[^a-z0-9]+','_');
        savefig(figures(k),fullfile(figuresFolder,[fileName '.fig']));
        temporaryImage=[tempname '.png'];
        exportgraphics(figures(k),temporaryImage,'Resolution',150);
        movefile(temporaryImage,fullfile(figuresFolder,[fileName '.png']));
        set(figures(k),'Tag','WindSurrogateComparisonSaved');
        if strcmp(figures(k).Visible,'off'), close(figures(k)); end
    end
end

function summary = summarize_comparison(results)
    summary=table();
    for k=1:numel(results)
        s=results(k).learningSummary; n=height(results(k).trainingDataset);
        summary=[summary;table(results(k).method,s.Iteration(end),n,s.FCM_RMSE_All(end),s.XYZ_RMSE_All_m(end), ...
            s.FCM_RMSE_Unseen(end),s.XYZ_RMSE_Unseen_m(end), ...
            s.FCM_MAE_All(end),s.XYZ_MAE_All_m(end),s.FCM_MAE_Unseen(end),s.XYZ_MAE_Unseen_m(end), ...
            'VariableNames',{'Method','LastIteration','SampleCount','FCM_RMSE_All','XYZ_RMSE_All_m', ...
            'FCM_RMSE_Unseen','XYZ_RMSE_Unseen_m','FCM_MAE_All','XYZ_MAE_All_m', ...
            'FCM_MAE_Unseen','XYZ_MAE_Unseen_m'})]; %#ok<AGROW>
    end
end

function plot_comparison_history(results,settings)
    fig=experiment_figure('Learning history comparison',settings,[80 60 1300 760]);
    layout=tiledlayout(fig,2,3,'TileSpacing','compact','Padding','compact');
    fields={'FCM_RMSE_All','XYZ_RMSE_All_m','SampleCount','MaxFCMStd_Unseen','MaxXYZStd_Unseen_m'};
    titles={'FCM RMSE: all original grid points','XYZ RMSE: all original grid points', ...
        'Unique observed scenarios','FCM maximum uncertainty: not used for training', ...
        'XYZ maximum uncertainty: not used for training'};
    for panel=1:5
        ax=nexttile(layout,panel); hold(ax,'on');
        for k=1:numel(results)
            s=results(k).learningSummary;
            plot(ax,s.Iteration,s.(fields{panel}),'LineWidth',1.5,'DisplayName',results(k).method);
        end
        grid(ax,'on'); xlabel(ax,'Adaptive iteration (initial=0)'); title(ax,titles{panel});
        legend(ax,'Location','best','Interpreter','none');
        if panel==2 || panel==5, ylabel(ax,'m'); end
    end
    ax=nexttile(layout,6); hold(ax,'on');
    for k=1:numel(results)
        s=results(k).learningSummary;
        plot(ax,s.Iteration,s.XYZ_RMSE_Unseen_m,'LineWidth',1.5,'DisplayName',results(k).method);
    end
    grid(ax,'on'); xlabel(ax,'Adaptive iteration (initial=0)'); ylabel(ax,'RMSE (m)');
    title(ax,{'XYZ RMSE: locations not used for training','Each model has different evaluation locations'});
    legend(ax,'Location','best','Interpreter','none');
    title(layout,'Each model uses its own UCB; all-grid RMSE compares the same GT grid');
end

function plot_mae_history(results,settings)
    fig=experiment_figure('MAE learning history comparison',settings,[80 60 1300 760]);
    layout=tiledlayout(fig,2,2,'TileSpacing','compact','Padding','compact');
    fields={'FCM_MAE_All','XYZ_MAE_All_m','FCM_MAE_Unseen','XYZ_MAE_Unseen_m'};
    titles={'FCM MAE: all original grid points','XYZ MAE: all original grid points', ...
        'FCM MAE: locations not used for training','XYZ MAE: locations not used for training'};
    for panel=1:4
        ax=nexttile(layout,panel); hold(ax,'on');
        for k=1:numel(results)
            s=results(k).learningSummary;
            plot(ax,s.Iteration,s.(fields{panel}),'LineWidth',1.5,'DisplayName',results(k).method);
        end
        grid(ax,'on'); xlabel(ax,'Adaptive iteration (initial=0)'); title(ax,titles{panel});
        if mod(panel,2)==0, ylabel(ax,'MAE (m)'); else, ylabel(ax,'MAE (dimensionless)'); end
        legend(ax,'Location','best','Interpreter','none');
    end
    title(layout,{'MAE = mean absolute prediction error; evaluation only', ...
        'All-grid MAE uses the same GT grid; unseen locations differ between models'});
end

function plot_observed_locations(space,results,settings)
    fig=experiment_figure('Observed locations comparison',settings,[80 60 1500 850]);
    layout=tiledlayout(fig,2,3,'TileSpacing','compact','Padding','compact');
    for k=1:numel(results)
        ax=nexttile(layout); t=results(k).trainingDataset; initial=t.ObservationIteration==0;
        scatter(ax,t.WindY_mps(~initial),t.WindX_mps(~initial),28,t.ObservationIteration(~initial),'filled');
        hold(ax,'on'); scatter(ax,t.WindY_mps(initial),t.WindX_mps(initial),32,'k','filled');
        colorbar(ax); colormap(ax,parula(256)); caxis(ax,[0 max(1,max(t.ObservationIteration))]);
        axis(ax,'equal'); xlim(ax,space.windValues_mps([1 end])); ylim(ax,space.windValues_mps([1 end]));
        set(ax,'XDir','reverse','YDir','normal');
        xlabel(ax,'Wind Y (m/s)'); ylabel(ax,'Wind X (m/s)'); grid(ax,'on');
        title(ax,{char(results(k).method),sprintf('n=%d',height(t))},'Interpreter','none');
    end
    title(layout,'Same initial DoE (black); independently selected UCB points (color = iteration)');
end

function plot_parameter_history(results,settings)
    fields={'LengthX_mps','LengthY_mps','SignalStd','NoiseStd','ConstantMean'};
    labels={'Wind X length scale (m/s)','Wind Y length scale (m/s)', ...
        'Signal standard deviation','Noise standard deviation','Constant mean (Beta)'};
    for output=["FCM","XYZ error"]
        fig=experiment_figure(char(output+" parameter history"),settings,[80 60 1250 740]);
        layout=tiledlayout(fig,2,3,'TileSpacing','compact','Padding','compact');
        for panel=1:5
            ax=nexttile(layout,panel); hold(ax,'on');
            for k=1:numel(results)
                t=results(k).parameterHistory; t=t(t.Output==output,:);
                plot(ax,t.Iteration,t.(fields{panel}),'LineWidth',1.5,'DisplayName',results(k).method);
            end
            grid(ax,'on'); xlabel(ax,'Adaptive iteration (initial=0)'); title(ax,labels{panel});
            legend(ax,'Location','best','Interpreter','none');
        end
        title(layout,output+" parameters | length scales expressed in physical m/s");
    end
end

%% ===================== 로컬 함수: 회차별 UCB 지도 =====================
function plot_sampling_evolution_scaled(resultsMatFile,xyzPlotLimits_m)
% 새 스크립트 전용 로컬 그림 함수. 저장된 모델/예측만 읽으며 재학습하지 않습니다.

%% 그림 설정: 모든 회차·방법·GT에서 같은 색 범위를 사용합니다.
settings.iterationInterval = 10;       % 0/1, 10/11, 20/21, ... + 실제 마지막 회차
settings.maximumSnapshotColumns = 6; % GT 참고 열은 별도
settings.fcmPredictionLimits = [0 1];
settings.xyzPredictionLimits_m = xyzPlotLimits_m;
settings.fcmUncertaintyLimits = [0 1];
settings.xyzUncertaintyLimits_m = xyzPlotLimits_m;
settings.fcmErrorLimits = [0 1];
settings.xyzErrorLimits_m = xyzPlotLimits_m;
settings.figureVisible = 'off';       % 많은 창을 열지 않고 PNG/FIG 저장 후 닫습니다.
settings.exportResolution = 150;

resultsMatFile = char(resultsMatFile);
assert(isfile(resultsMatFile),'결과 MAT 파일을 찾을 수 없습니다: %s',resultsMatFile);
saved = load(resultsMatFile,'experimentSettings','parameterSpace','groundTruthDataset','comparisonResults');
assert(all(isfield(saved,{'experimentSettings','parameterSpace','groundTruthDataset','comparisonResults'})), ...
    'original 격자의 서로게이트 results.mat을 선택하세요.');
space = saved.parameterSpace;
truth = saved.groundTruthDataset;
assert(height(truth)==space.scenarioCount && ...
    isequal(truth{:,{'WindX_mps','WindY_mps'}},space.inputs_mps), ...
    '관측 공간과 GT 격자가 다릅니다. 이 함수는 original-grid 결과용입니다.');
resultsFolder = fileparts(resultsMatFile);
if isempty(resultsFolder), resultsFolder = pwd; end

for methodNumber = 1:numel(saved.comparisonResults)
    result = saved.comparisonResults(methodNumber);
    history = result.learningHistory;
    iterations = [history.iteration];
    assert(isequal(iterations,0:iterations(end)), 'Iter 0부터 연속된 학습 이력이 필요합니다.');
    baseIterations = 0:settings.iterationInterval:iterations(end);
    snapshots = unique([baseIterations,baseIterations+1,iterations(end)]);
    snapshots = snapshots(snapshots<=iterations(end));
    pageCount = ceil(numel(snapshots)/settings.maximumSnapshotColumns);
    methodFolder = fullfile(resultsFolder,sprintf('%02d_%s',methodNumber, ...
        regexprep(lower(char(result.method)),'[^a-z0-9]+','_')));
    outputFolder = fullfile(methodFolder,'figures','sampling_evolution');
    if ~isfolder(outputFolder), mkdir(outputFolder); end
    for output = ["FCM","XYZ"]
        spec = output_specification(output,truth,settings);
        for page = 1:pageCount
            first = (page-1)*settings.maximumSnapshotColumns+1;
            selected = snapshots(first:min(first+settings.maximumSnapshotColumns-1,numel(snapshots)));
            fig = draw_evolution_page(space,history,selected,result.method,spec,settings);
            fig.UserData = struct('output',output,'snapshotIterations',selected, ...
                'samplingTime',"Map after Iter t; highlights are actual selections for Iter t+1", ...
                'meanLimits',spec.limits{1},'uncertaintyLimits',spec.limits{2}, ...
                'absoluteErrorLimits',spec.limits{3});
            fileName = sprintf('%s_sampling_evolution_page%02d_iter%03d_%03d', ...
                lower(char(output)),page,selected(1),selected(end));
            savefig(fig,fullfile(outputFolder,[fileName '.fig']));
            temporaryImage = [tempname '.png'];
            exportgraphics(fig,temporaryImage,'Resolution',settings.exportResolution);
            movefile(temporaryImage,fullfile(outputFolder,[fileName '.png']));
            close(fig);
        end
    end
    fprintf('%s | sampling evolution: %d pages/output | %s\n',result.method,pageCount,outputFolder);
end
end

function spec = output_specification(output,truth,settings)
    spec.output = output;
    spec.palettes = {jet(256), ...
        interp1([0 1],[1 1 1;0.05 0.25 0.65],linspace(0,1,256)), ...
        interp1([0 1],[1 1 1;0.75 0 0.05],linspace(0,1,256))};
    if output=="FCM"
        spec.truth = truth.FCM;
        spec.meanField = 'fcmMean'; spec.stdField = 'fcmLatentStd';
        spec.limits = {settings.fcmPredictionLimits,settings.fcmUncertaintyLimits,settings.fcmErrorLimits};
        spec.colorbarLabels = {'GP output mean: FCM','UCB uncertainty: sigma (FCM)', ...
            'Evaluation only: |GP mean - GT| (FCM)'};
        spec.palettes{1} = flipud(jet(256));
        spec.unit = '';
    else
        spec.truth = truth.XYZError_m;
        spec.meanField = 'xyzErrorMean_m'; spec.stdField = 'xyzErrorLatentStd_m';
        spec.limits = {settings.xyzPredictionLimits_m,settings.xyzUncertaintyLimits_m,settings.xyzErrorLimits_m};
        spec.colorbarLabels = {'GP output mean: XYZ position error (m)','UCB uncertainty: sigma (m)', ...
            'Evaluation only: |GP mean - GT| (m)'};
        spec.unit = ' m';
    end
end

function fig = draw_evolution_page(space,history,snapshots,method,spec,settings)
    nColumns = numel(snapshots)+1;
    fig = figure('Name',sprintf('%s | %s sampling evolution | Iter %d-%d', ...
        method,spec.output,snapshots(1),snapshots(end)), ...
        'NumberTitle','off','Color','w','Visible',settings.figureVisible, ...
        'Position',[50 50 max(1100,240*nColumns+120) 900],'Tag','SurrogateSamplingEvolution');
    layout = tiledlayout(fig,3,1,'TileSpacing','compact','Padding','compact');
    title(layout,{sprintf('%s: %s | UCB inputs and prediction evaluation',spec.output,method), ...
        'Top two rows: GP mean and sigma with actual next selections | Bottom row: evaluation only'}, ...
        'Interpreter','none','FontSize',13);
    rowNames = {'UCB: GP output mean','UCB: uncertainty','Evaluation: absolute error'};
    for row = 1:3
        rowLayout = tiledlayout(layout,1,nColumns,'TileSpacing','compact','Padding','compact');
        rowLayout.Layout.Tile = row;
        if row==3
            title(rowLayout,'EVALUATION ONLY: absolute prediction error and RMSE; not used by UCB', ...
                'FontSize',11,'Color',[0.55 0 0.05],'Interpreter','none');
        end
        reference = nexttile(rowLayout,1);
        reference.Tag = sprintf('Evolution_%s_reference_row%d',spec.output,row);
        if row==1
            draw_map(reference,space,spec.truth,spec.limits{row},spec.palettes{row});
            title(reference,{'GT reference',saturation_label(spec.truth,spec.limits{row})},'FontSize',10);
            ylabel(reference,'Wind X (m/s)');
        else
            draw_reference_notes(reference,row,spec);
        end
        for column = 1:numel(snapshots)
            iteration = snapshots(column);
            h = history(iteration+1);
            meanValues = h.predictions.(spec.meanField);
            assert(numel(meanValues)==space.scenarioCount,'저장 예측과 격자 크기가 다릅니다.');
            if row==1
                values = meanValues;
            elseif row==2
                values = h.predictions.(spec.stdField);
            else
                values = abs(meanValues-spec.truth);
            end
            ax = nexttile(rowLayout,column+1);
            ax.Tag = sprintf('Evolution_%s_row%d_iter%03d',spec.output,row,iteration);
            draw_map(ax,space,values,spec.limits{row},spec.palettes{row});
            ax.UserData = struct('iteration',iteration,'row',row,'output',spec.output);
            draw_sampling_points(ax,space,history,iteration,row<=2);
            clipping = saturation_label(values,spec.limits{row});
            if row==1
                if iteration < history(end).iteration
                    nextIteration = history(iteration+2).iteration;
                    if mod(nextIteration,2)==1, direction='Risk'; else, direction='Good'; end
                    phase = sprintf('Next %d: %s',nextIteration,direction);
                else
                    phase = 'Final';
                end
                title(ax,{sprintf('GP mean | Iter %d | n=%d',iteration,h.sampleCount),phase,clipping},'FontSize',10);
            else
                if row==2
                    label = sprintf('max sigma = %.3g%s',max(values),spec.unit);
                else
                    label = sprintf('Evaluation RMSE = %.3g%s',sqrt(mean(values.^2)),spec.unit);
                end
                title(ax,{label,clipping},'FontSize',10,'Interpreter','none');
            end
            if column==1, ylabel(ax,{rowNames{row},'Wind X (m/s)'}); end
            if row==3, xlabel(ax,'Wind Y (m/s)'); end
        end
        bar = colorbar(ax);
        bar.Layout.Tile = 'east';
        bar.Label.String = spec.colorbarLabels{row};
        bar.FontSize = 9;
    end
end

function draw_map(ax,space,values,limits,palette)
    map = reshape(values,space.gridSize,space.gridSize);
    imagesc(ax,space.windValues_mps,space.windValues_mps,map);
    colormap(ax,palette); clim(ax,limits);
    increment = diff(space.windValues_mps(1:2));
    bounds = space.windValues_mps([1 end])+[-0.5 0.5]*increment;
    set(ax,'XDir','reverse','YDir','normal','XLim',bounds,'YLim',bounds, ...
        'XTick',linspace(space.windValues_mps(1),space.windValues_mps(end),5), ...
        'YTick',linspace(space.windValues_mps(1),space.windValues_mps(end),5),'FontSize',8);
    axis(ax,'image'); box(ax,'on');
end

function draw_sampling_points(ax,space,history,iteration,showNext)
    h = history(iteration+1);
    indices = h.trainingIndices(:);
    hold(ax,'on');
    scatter(ax,space.inputs_mps(indices,2),space.inputs_mps(indices,1),8, ...
        [0.3 0.3 0.3],'filled','MarkerEdgeColor','none','MarkerFaceAlpha',0.7,'Tag','EvolutionObserved');
    if ~showNext || iteration==history(end).iteration, return; end
    next = history(iteration+2);
    reasons = string(next.newSelectionReasons(:));
    indices = next.newScenarioIndices(:);
    assert(~any(ismember(indices,h.trainingIndices)),'다음 관측점이 이미 관측된 위치입니다.');
    selectors = {contains(reasons,'FCM'),contains(reasons,'XYZ')};
    assert(all(selectors{1}|selectors{2}),'관측점 선택 사유에 FCM 또는 XYZ가 필요합니다.');
    markers = {'o','^'}; tags = {'EvolutionNextFCM','EvolutionNextXYZ'};
    for k = 1:2
        selected = indices(selectors{k});
        if isempty(selected), continue; end
        scatter(ax,space.inputs_mps(selected,2),space.inputs_mps(selected,1),48, ...
            [0.95 0.08 0.08],markers{k},'filled','MarkerEdgeColor','k','LineWidth',0.6, ...
            'Clipping','off','Tag',tags{k});
    end
end

function draw_reference_notes(ax,row,spec)
    axis(ax,[0 1 0 1]); axis(ax,'off');
    hold(ax,'on');
    old = scatter(ax,NaN,NaN,12,[0.3 0.3 0.3],'filled');
    if row==2
        title(ax,'UCB sampling maps','FontSize',10,'Interpreter','none');
        fcm = scatter(ax,NaN,NaN,48,[0.95 0.08 0.08],'o','filled','MarkerEdgeColor','k');
        xyz = scatter(ax,NaN,NaN,48,[0.95 0.08 0.08],'^','filled','MarkerEdgeColor','k');
        legend(ax,[old fcm xyz],{'Observed through t','Next: FCM criterion','Next: XYZ criterion'}, ...
            'Location','northwest','Box','off','FontSize',9);
        text(ax,0.03,0.38,{'GP mean and sigma select points','Red: actual next selections', ...
            sprintf('Fixed range: %g to %g%s',spec.limits{2},spec.unit), ...
            'Sigma = latent standard deviation'}, ...
            'VerticalAlignment','top','FontSize',9,'Interpreter','none');
    else
        title(ax,'Prediction error: evaluation only','FontSize',10);
        legend(ax,old,{'Observed through t'}, ...
            'Location','northwest','Box','off','FontSize',9);
        text(ax,0.03,0.55,{'Absolute error = |GP mean - GT|','RMSE summarizes the grid errors', ...
            'Not an input to UCB','No next-selection markers here', ...
            sprintf('Fixed range: %g to %g%s',spec.limits{3},spec.unit)}, ...
            'VerticalAlignment','top','FontSize',9,'Interpreter','none');
    end
end

function label = saturation_label(values,limits)
    below = nnz(values<limits(1)); above = nnz(values>limits(2));
    parts = strings(0,1);
    if below>0, parts(end+1)=sprintf('<%g: %d',limits(1),below); end
    if above>0, parts(end+1)=sprintf('>%g: %d',limits(2),above); end
    label = char(strjoin(parts,' | '));
end

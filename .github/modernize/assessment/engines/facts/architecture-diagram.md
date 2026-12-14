# Code Architecture and Workflow Diagrams

These diagrams summarize the Python experiment runner for AWS Lambda anomaly detection and root-cause analysis. They cover the main code boundaries, the lifecycle of one campaign window, and how recorded outputs become evaluation results.

## Application Architecture

<!-- mermaid-checked: no \n, no em-dash/en-dash, no {} in labels, subgraphs are id["label"], arrows are -->|"label"|, all subgraphs closed by end, ids unique -->
```mermaid
flowchart TD
    subgraph Entry["CLI and Configuration"]
        CLI["lambda-rca CLI"]
        Config["YAML experiment and ablation config"]
    end
    subgraph Experiment["Experiment Harness"]
        Campaign["Campaign planner and runner"]
        Faults["Fault injection and recovery"]
        Snapshot["Snapshot and drift detection"]
        WindowData[("Windows labels and snapshots")]
    end
    subgraph AgentLayer["Agent Analysis"]
        Runner["AgentRunner"]
        Context["MCP and custom tools L0 to L4"]
        Claude["Claude on Amazon Bedrock"]
        AppRepo["Benchmark app Git repository"]
        RunData[("Agent answers and run traces")]
    end
    subgraph BaselineLayer["Baseline and Evaluation"]
        Baselines["Threshold Isolation Forest and drift"]
        BaselineData[("Baseline predictions")]
        Evaluation["Metrics and aggregation"]
        Results[("CSV Markdown and figure files")]
    end
    subgraph AWSLayer["AWS and Benchmark App"]
        Lambda["AWS Lambda benchmark functions"]
        AwsServices["CloudWatch IAM and CloudFormation"]
        Storage["S3 and DynamoDB benchmark resources"]
    end

    CLI -->|"loads"| Config
    CLI -->|"starts experiment"| Campaign
    Campaign -->|"injects or reverts"| Faults
    Campaign -->|"records observations"| Snapshot
    Faults -->|"changes test configuration"| Lambda
    Snapshot -->|"reads live state"| AwsServices
    Snapshot -->|"writes"| WindowData
    Campaign -->|"analyzes active window"| Runner
    Runner -->|"selects by level"| Context
    Runner -->|"prompts"| Claude
    Context -->|"reads telemetry and configuration"| AwsServices
    Context -->|"reads source and Git history"| AppRepo
    Runner -->|"writes"| RunData
    Baselines -->|"reads windows and metrics"| WindowData
    Baselines -->|"reads telemetry and drift records"| AwsServices
    Evaluation -->|"reads baseline predictions"| BaselineData
    Evaluation -->|"joins labels and windows"| WindowData
    Evaluation -->|"reads agent answers"| RunData
    Evaluation -->|"writes tables"| Results
    Baselines -->|"writes"| BaselineData
    Lambda -->|"uses"| Storage
```

### Technology Stack Summary

| Layer | Technology | Version | Purpose |
|---|---|---|---|
| Runtime | Python | 3.11+ | CLI, campaign orchestration, agent runner, analysis |
| CLI and configuration | argparse, PyYAML | Python standard library; PyYAML 6+ | Command dispatch and YAML configuration |
| AWS access | boto3 | 1.35+ | Harness and agent AWS sessions and service clients |
| Agent | Strands Agents, Amazon Bedrock Claude | Strands Agents 1+; model configured in YAML | Tool-using anomaly detection and root-cause analysis |
| Tool access | MCP and project custom tools | MCP 1.9+ | Read-only telemetry, IAM, IaC, source, and Git context |
| Baselines and metrics | pandas, NumPy, scikit-learn | pandas 2.2+; NumPy 1.26+; scikit-learn 1.5+ | Prediction generation, aggregation, Isolation Forest |
| Figures | Matplotlib | 3.8+ | Thesis evaluation plots |
| Tests | pytest | 8+ | Offline unit tests |

### Data Storage and External Services

The harness interacts with AWS Lambda, CloudWatch, IAM, and CloudFormation using boto3. The benchmark application also uses S3 and DynamoDB. The agent invokes Claude through Amazon Bedrock and receives read-only MCP/custom tools according to its configured ablation level. Experiment state and outputs are stored as JSON/JSONL and CSV files under the configured data and results directories; there is no application database in the analysis pipeline.

### Key Architectural Decisions

- The CLI loads configuration and dispatches to focused harness, agent, baseline, and evaluation modules.
- Fault injection and recovery are paired per window, with saved state supporting explicit recovery after interruption.
- Agent context is configured by ablation level, while prediction outputs are normalized for shared evaluation with non-LLM baselines.

## Campaign Window Flow

<!-- mermaid-checked: no \n, no em-dash/en-dash, no {} in labels, subgraphs are id["label"], arrows are -->|"label"|, all subgraphs closed by end, ids unique -->
```mermaid
flowchart TD
    WStart["campaign command"] --> WConfig["load config and plan windows"]
    WConfig --> WFilter["skip completed windows and apply filters"]
    WFilter --> WMode["dry-run or live campaign"]
    WMode -->|"dry run"| WDry["create dry-run label"]
    WMode -->|"live run"| WKind["fault window or normal window"]
    WKind -->|"fault"| WInject["inject fault and persist saved state"]
    WKind -->|"normal"| WNoFault["continue without injection"]
    WInject --> WDrift["run drift check at configured offset"]
    WNoFault --> WDrift
    WDrift --> WWait["wait until window end"]
    WWait --> WSnapshot["capture live configuration snapshot"]
    WSnapshot --> WRecord["write window record and label data"]
    WRecord --> WAnalyze["run agent when hold mode is enabled"]
    WAnalyze --> WCleanup["finally revert fault and clear saved state"]
    WCleanup --> WLabel["append final label"]
    WLabel --> WRecovery["wait through recovery period"]
    WRecovery --> WNext["continue to next planned window"]
    WDry --> WNext
```

Each live fault window is analyzed while the injected configuration is still active when hold mode is enabled. The campaign records the time-bounded window, snapshot, and drift result; it then reverts injected state in a `finally` block before appending the label and waiting through recovery.

## Prediction and Results Pipeline

<!-- mermaid-checked: no \n, no em-dash/en-dash, no {} in labels, subgraphs are id["label"], arrows are -->|"label"|, all subgraphs closed by end, ids unique -->
```mermaid
flowchart LR
    subgraph Inputs["Recorded Experiment Inputs"]
        PWindows[("Windows and labels")]
        PMetrics[("CloudWatch metrics cache")]
        PDrift[("CloudFormation drift records")]
        PAgent[("Agent run JSON files")]
    end
    subgraph Prediction["Prediction Generation"]
        PThreshold["Threshold baseline"]
        PForest["Isolation Forest baseline"]
        PDriftModel["Drift baseline"]
        PAgentRunner["Claude agent L0 to L4"]
        PPredictions[("Baseline and agent predictions")]
    end
    subgraph Evaluation["Evaluation and Outputs"]
        PJoin["Join predictions with labels"]
        PMetricsCalc["Detection localization cost and TTD metrics"]
        PTables[("CSV and Markdown tables")]
        PPlots["Evaluation plots"]
    end

    PWindows -->|"window ranges"| PMetrics
    PWindows -->|"analysis windows"| PAgentRunner
    PAgentRunner -->|"writes runs"| PAgent
    PWindows -->|"window ids"| PDrift
    PMetrics -->|"features"| PThreshold
    PMetrics -->|"training and window features"| PForest
    PDrift -->|"drift outcomes"| PDriftModel
    PThreshold --> PPredictions
    PForest --> PPredictions
    PDriftModel --> PPredictions
    PAgent --> PPredictions
    PWindows -->|"ground truth"| PJoin
    PPredictions --> PJoin
    PJoin --> PMetricsCalc
    PMetricsCalc --> PTables
    PTables -->|"summary CSV"| PPlots
```

The baselines command emits threshold, Isolation Forest, and CloudFormation drift predictions. Agent runs are saved separately. Evaluation joins both prediction sources to campaign labels, computes detection, localization, cost, and time-to-detect metrics, and writes tables; the plots command reads the summary CSV to produce figures.

### Component Inventory

| Component | Layer | Type | Responsibility |
|---|---|---|---|
| `cli.py` | Entry | CLI | Parses commands and dispatches work |
| `config.py` | Configuration | Config loader | Loads experiment and ablation YAML |
| `harness/campaign.py` | Harness | Orchestrator | Plans windows, manages fault lifecycle, writes labels |
| `harness/faults.py` | Harness | Fault library | Injects and reverts benchmark anomalies |
| `harness/snapshot.py` | Harness | AWS integration | Captures configuration and CloudFormation drift |
| `agent/runner.py` | Agent | Agent runner | Builds context/tools, invokes Claude, stores run records |
| `agent/tools/` | Agent | MCP and custom tools | Supplies configured read-only evidence to the agent |
| `baselines/run.py` | Baselines | Prediction runner | Applies all configured non-LLM baselines |
| `evaluation/evaluate.py` | Evaluation | Metrics pipeline | Joins predictions and labels and writes result tables |
| `evaluation/plots.py` | Evaluation | Plot generator | Generates figures from evaluation summaries |

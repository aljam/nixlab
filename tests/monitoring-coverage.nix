{
  pkgs,
  hosts,
}:
let
  inherit (pkgs) lib;

  hostReports = lib.mapAttrsToList (
    hostname: host:
    let
      cfg = host.config;
      prometheusServerEnabled = cfg.modules.features.prometheus-server.enable or false;
      scrapeJobs = cfg.services.prometheus.scrapeConfigs or [ ];
      jobNames = map (job: job.job_name or "") scrapeJobs;
      nodeExporterEnabled = cfg.services.prometheus.exporters.node.enable or false;
      ruleFiles = cfg.services.prometheus.ruleFiles or [ ];
      driftMonitoringEnabled = cfg.modules.features.drift-monitoring.enable or false;
      criticalUnits = cfg.modules.features.drift-monitoring.criticalUnits or [ ];
    in
    {
      inherit
        hostname
        prometheusServerEnabled
        jobNames
        nodeExporterEnabled
        ruleFiles
        driftMonitoringEnabled
        criticalUnits
        ;
    }
  ) hosts;

  missingScrapeJobs = lib.filter (
    report: report.prometheusServerEnabled && report.jobNames == [ ]
  ) hostReports;

  unscrapedNodeExporters = lib.filter (
    report:
    report.prometheusServerEnabled
    && report.nodeExporterEnabled
    && !lib.any (job: lib.hasInfix "node" job) report.jobNames
  ) hostReports;

  missingRuleFiles = lib.concatMap (
    report:
    map (ruleFile: {
      inherit report;
      ruleFile = toString ruleFile;
    }) (lib.filter (ruleFile: !builtins.pathExists ruleFile) report.ruleFiles)
  ) (lib.filter (report: report.prometheusServerEnabled) hostReports);

  emptyRuleFiles = lib.concatMap (
    report:
    lib.filter (
      ruleFile:
      let
        content = builtins.readFile ruleFile;
      in
      !lib.hasInfix "- alert:" content
    ) report.ruleFiles
  ) (lib.filter (report: report.prometheusServerEnabled) hostReports);

  criticalServiceUncovered = lib.filter (
    report:
    report.prometheusServerEnabled
    && !lib.any (
      candidate: candidate.driftMonitoringEnabled && candidate.criticalUnits != [ ]
    ) hostReports
  ) hostReports;

  errors =
    map (report: "${report.hostname}: Prometheus is enabled but has no scrape jobs.") missingScrapeJobs
    ++ map (
      report: "${report.hostname}: node_exporter is enabled but is not scraped."
    ) unscrapedNodeExporters
    ++ map (
      missing: "${missing.report.hostname}: Prometheus rule file does not exist: ${missing.ruleFile}"
    ) missingRuleFiles
    ++ map (
      report: "${report.hostname}: Prometheus rule file contains no alerts: ${toString report.ruleFiles}"
    ) emptyRuleFiles
    ++ map (
      report:
      "${report.hostname}: CriticalServiceFailed is loaded, but no drift-monitored host configures criticalUnits."
    ) criticalServiceUncovered;
in
if errors == [ ] then
  pkgs.runCommand "monitoring-coverage" { } "touch $out"
else
  throw (lib.concatStringsSep "\n" errors)

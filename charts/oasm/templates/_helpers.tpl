{{/*
Expand the name of the chart.
*/}}
{{- define "oasm.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a fully qualified app name (release-scoped).
*/}}
{{- define "oasm.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{/*
Component-scoped name, e.g. <release>-oasm-core-api.
Usage: {{ include "oasm.componentName" (dict "root" . "component" "core-api") }}
*/}}
{{- define "oasm.componentName" -}}
{{- printf "%s-%s" (include "oasm.fullname" .root) .component | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Chart name and version label value.
*/}}
{{- define "oasm.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Common labels applied to every object.
*/}}
{{- define "oasm.labels" -}}
helm.sh/chart: {{ include "oasm.chart" . }}
{{ include "oasm.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: oasm
{{- with .Values.global.commonLabels }}
{{ toYaml . }}
{{- end }}
{{- end }}

{{/*
Base selector labels (release-wide).
*/}}
{{- define "oasm.selectorLabels" -}}
app.kubernetes.io/name: {{ include "oasm.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{/*
Component selector labels.
Usage: {{ include "oasm.componentSelectorLabels" (dict "root" . "component" "core-api") }}
*/}}
{{- define "oasm.componentSelectorLabels" -}}
{{ include "oasm.selectorLabels" .root }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/*
Component labels (common + component).
*/}}
{{- define "oasm.componentLabels" -}}
{{ include "oasm.labels" .root }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/*
ServiceAccount name.
*/}}
{{- define "oasm.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "oasm.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{/*
Resolve an image tag: component tag if set, else global.imageTag.
Usage: {{ include "oasm.imageTag" (dict "root" . "tag" .Values.console.image.tag) }}
*/}}
{{- define "oasm.imageTag" -}}
{{- default .root.Values.global.imageTag .tag }}
{{- end }}

{{/*
Names of dependent services.
*/}}
{{- define "oasm.postgres.fullname" -}}
{{- include "oasm.componentName" (dict "root" . "component" "postgres") }}
{{- end }}
{{- define "oasm.redis.fullname" -}}
{{- include "oasm.componentName" (dict "root" . "component" "redis") }}
{{- end }}
{{- define "oasm.rustfs.fullname" -}}
{{- include "oasm.componentName" (dict "root" . "component" "rustfs") }}
{{- end }}
{{- define "oasm.geoip.fullname" -}}
{{- include "oasm.componentName" (dict "root" . "component" "geoip") }}
{{- end }}
{{- define "oasm.coreApi.fullname" -}}
{{- include "oasm.componentName" (dict "root" . "component" "core-api") }}
{{- end }}
{{- define "oasm.console.fullname" -}}
{{- include "oasm.componentName" (dict "root" . "component" "console") }}
{{- end }}

{{/*
Effective Postgres host: external override or bundled service name.
*/}}
{{- define "oasm.postgres.host" -}}
{{- if .Values.postgres.enabled -}}
{{- include "oasm.postgres.fullname" . -}}
{{- else -}}
{{- required "postgres.auth.externalHost is required when postgres.enabled=false" .Values.postgres.auth.externalHost -}}
{{- end -}}
{{- end }}

{{- define "oasm.postgres.port" -}}
{{- if .Values.postgres.enabled -}}5432{{- else -}}{{ .Values.postgres.auth.externalPort }}{{- end -}}
{{- end }}

{{/*
Effective REDIS_URL: explicit override or built from the bundled redis.
*/}}
{{- define "oasm.redis.url" -}}
{{- if .Values.redis.urlOverride -}}
{{- .Values.redis.urlOverride -}}
{{- else -}}
{{- printf "redis://:%s@%s:6379/0" .Values.redis.password (include "oasm.redis.fullname" .) -}}
{{- end -}}
{{- end }}

{{/*
Effective rustfs endpoint.
*/}}
{{- define "oasm.rustfs.endpoint" -}}
{{- if .Values.coreApi.rustfs.endpoint -}}
{{- .Values.coreApi.rustfs.endpoint -}}
{{- else -}}
{{- printf "http://%s:%v" (include "oasm.rustfs.fullname" .) .Values.rustfs.port -}}
{{- end -}}
{{- end }}

{{/*
Name of the shared Secret holding credentials.
*/}}
{{- define "oasm.secretName" -}}
{{- include "oasm.componentName" (dict "root" . "component" "secrets") }}
{{- end }}

{{/*
An initContainer that blocks until every given host:port becomes reachable.
Usage: {{ include "oasm.waitFor" (dict "name" "wait-deps" "targets" (list "host:5432" "host:6379")) | nindent 8 }}
*/}}
{{- define "oasm.waitFor" -}}
- name: {{ .name }}
  image: busybox:1.36
  command:
    - sh
    - -c
    - |
      {{- range .targets }}
      echo "Waiting for {{ . }} ..."
      until nc -z {{ . | replace ":" " " }}; do sleep 2; done
      {{- end }}
      echo "All dependencies are reachable."
{{- end }}

{{/*
imagePullSecrets block.
*/}}
{{- define "oasm.imagePullSecrets" -}}
{{- with .Values.global.imagePullSecrets }}
imagePullSecrets:
{{- toYaml . | nindent 0 }}
{{- end }}
{{- end }}

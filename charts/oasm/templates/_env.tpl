{{/*
Postgres connection env vars (shared by core-api and migration).
*/}}
{{- define "oasm.postgresEnv" -}}
- name: POSTGRES_HOST
  value: {{ include "oasm.postgres.host" . | quote }}
- name: POSTGRES_PORT
  value: {{ include "oasm.postgres.port" . | quote }}
- name: POSTGRES_USERNAME
  value: {{ .Values.postgres.auth.username | quote }}
- name: POSTGRES_DB
  value: {{ .Values.postgres.auth.database | quote }}
- name: POSTGRES_SSL
  value: {{ .Values.postgres.ssl | quote }}
- name: POSTGRES_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ include "oasm.secretName" . }}
      key: POSTGRES_PASSWORD
{{- end }}

{{/*
Full core-api env: db + app config + backing services.
*/}}
{{- define "oasm.coreApiEnv" -}}
{{ include "oasm.postgresEnv" . }}
- name: PORT
  value: {{ .Values.config.apiHttpPort | quote }}
- name: GEO_IP_URL
  value: {{ printf "%s:%v" (include "oasm.geoip.fullname" .) .Values.geoip.port | quote }}
- name: RUSTFS_ENDPOINT
  value: {{ include "oasm.rustfs.endpoint" . | quote }}
- name: OASM_CLOUD_APIKEY
  valueFrom:
    secretKeyRef:
      name: {{ include "oasm.secretName" . }}
      key: OASM_CLOUD_APIKEY
- name: REDIS_URL
  valueFrom:
    secretKeyRef:
      name: {{ include "oasm.secretName" . }}
      key: REDIS_URL
- name: RUSTFS_ACCESS_KEY
  valueFrom:
    secretKeyRef:
      name: {{ include "oasm.secretName" . }}
      key: RUSTFS_ACCESS_KEY
- name: RUSTFS_SECRET_KEY
  valueFrom:
    secretKeyRef:
      name: {{ include "oasm.secretName" . }}
      key: RUSTFS_SECRET_KEY
{{- end }}

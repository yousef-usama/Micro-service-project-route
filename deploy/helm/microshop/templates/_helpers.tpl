{{- define "microshop.selector" -}}
app.kubernetes.io/name: {{ .name }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
{{- end }}

{{- define "microshop.labels" -}}
{{ include "microshop.selector" . }}
app.kubernetes.io/part-of: microshop
app.kubernetes.io/managed-by: {{ .root.Release.Service }}
helm.sh/chart: {{ .root.Chart.Name }}-{{ .root.Chart.Version }}
{{- end }}

{{- define "microshop.podSecurity" -}}
runAsNonRoot: true
runAsUser: {{ .uid }}
runAsGroup: {{ .gid }}
fsGroup: {{ .gid }}
fsGroupChangePolicy: OnRootMismatch
seccompProfile:
  type: RuntimeDefault
{{- end }}

{{- define "microshop.containerSecurity" -}}
allowPrivilegeEscalation: false
readOnlyRootFilesystem: true
privileged: false
capabilities:
  drop: [ALL]
{{- end }}

{{- define "microshop.pullSecrets" -}}
{{- with .Values.image.pullSecret }}
imagePullSecrets:
  - name: {{ . }}
{{- end }}
{{- end }}

{{- /* Mounts only the listed keys of the shared secret. */ -}}
{{- define "microshop.secretVolume" -}}
- name: secrets
  secret:
    secretName: {{ .root.Values.secretName }}
    defaultMode: 0440
    items:
      {{- range .keys }}
      - key: {{ . }}
        path: {{ . }}
      {{- end }}
{{- end }}

{{- define "microshop.serviceEnv" -}}
{{- $svc := .svc -}}
- name: PORT
  value: {{ $svc.port | quote }}
- name: REDIS_HOST
  value: redis
{{- with $svc.database }}
- name: DB_HOST
  value: postgres
- name: DB_NAME
  value: {{ . }}
{{- end }}
{{- if has "admin_password" $svc.secrets }}
- name: ADMIN_EMAIL
  value: {{ .root.Values.adminEmail | quote }}
{{- end }}
{{- $services := .root.Values.services }}
{{- range $svc.calls }}
- name: {{ . | upper | replace "-" "_" }}_URL
  value: http://{{ . }}:{{ (index $services .).port }}
{{- end }}
{{- end }}

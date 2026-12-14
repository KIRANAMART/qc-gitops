{{/* Common names and labels. "ctx" is the root context. */}}
{{- define "kiranamart-lib.fullname" -}}
{{- .Chart.Name | trunc 50 | trimSuffix "-" -}}
{{- end -}}

{{- define "kiranamart-lib.selectorLabels" -}}
app.kubernetes.io/name: {{ .ctx.Chart.Name }}
app.kubernetes.io/instance: {{ .ctx.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{- define "kiranamart-lib.labels" -}}
{{ include "kiranamart-lib.selectorLabels" . }}
app.kubernetes.io/part-of: kiranamart
app.kubernetes.io/managed-by: {{ .ctx.Release.Service }}
app.kubernetes.io/version: {{ .ctx.Values.image.tag | trunc 12 | quote }}
kiranamart.io/env: {{ .ctx.Values.global.env | default "dev" }}
{{- end -}}

{{/* Image reference. Tags are immutable commit SHAs (or vX.Y.Z); "latest" or empty fails the render. */}}
{{- define "kiranamart-lib.image" -}}
{{- $tag := required "image.tag is required (full commit SHA from the image pipeline)" .Values.image.tag | toString -}}
{{- if eq $tag "latest" -}}
{{- fail "image.tag must not be latest: use the immutable commit SHA" -}}
{{- end -}}
{{- printf "%s:%s" .Values.image.repository $tag -}}
{{- end -}}

{{/* Hostname of a component: <subdomain>.<global.domain>. */}}
{{- define "kiranamart-lib.host" -}}
{{- printf "%s.%s" .c.ingress.subdomain (required "global.domain is required (set in envs/<env>/env.yaml)" .ctx.Values.global.domain) -}}
{{- end -}}

{{/* Pod/container security defaults (non-root, no privilege escalation, no capabilities). */}}
{{- define "kiranamart-lib.containerSecurity" -}}
allowPrivilegeEscalation: false
runAsNonRoot: true
capabilities:
  drop: ["ALL"]
seccompProfile:
  type: RuntimeDefault
{{- end -}}

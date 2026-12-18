{{/*
Renders every enabled component of a service: one Deployment each, plus a Service
(when the component has a port) and an Ingress (when ingress.enabled).
Usage in a service chart: {{ include "kiranamart-lib.all" . }}
*/}}
{{- define "kiranamart-lib.all" -}}
{{- $ctx := . -}}
{{- include "kiranamart-lib.previewExtras" . }}
{{- range $name, $c := .Values.components }}
{{- if $c.enabled }}
{{- $args := dict "ctx" $ctx "component" $name "c" $c }}
---
{{ include "kiranamart-lib.deployment" $args }}
{{- if $c.port }}
---
{{ include "kiranamart-lib.service" $args }}
{{- end }}
{{- if and $c.port $c.ingress $c.ingress.enabled }}
---
{{ include "kiranamart-lib.ingress" $args }}
{{- end }}
{{- end }}
{{- end }}
{{- end -}}

{{- define "kiranamart-lib.envBlock" -}}
{{- $ctx := .ctx -}}
{{- $env := merge (dict) (.c.env | default dict) ($ctx.Values.env | default dict) -}}
{{- if $env }}
env:
{{- range $k, $v := $env }}
  - name: {{ $k }}
    value: {{ tpl (toString $v) $ctx | quote }}
{{- end }}
{{- end }}
{{- /* secretEnv: NAME -> {secret, key}. Reads one key of an existing Secret (e.g. the DB password
       from postgres-credentials), so the same value is never sealed twice. */}}
{{- with $ctx.Values.secretEnv }}
{{- if not $env }}
env:
{{- end }}
{{- range $k, $v := . }}
  - name: {{ $k }}
    valueFrom:
      secretKeyRef:
        name: {{ $v.secret }}
        key: {{ $v.key }}
{{- end }}
{{- end }}
{{- if $ctx.Values.envFromSecret }}
envFrom:
  # Created by External Secrets Operator (later) or by hand; optional so the pod starts without it.
  - secretRef:
      name: {{ $ctx.Values.envFromSecret }}
      optional: true
{{- end }}
{{- end -}}

{{- define "kiranamart-lib.deployment" -}}
{{- $ctx := .ctx -}}
{{- $c := .c -}}
{{- $name := printf "%s-%s" (include "kiranamart-lib.fullname" $ctx) .component -}}
apiVersion: apps/v1
kind: Deployment
metadata:
  name: {{ $name }}
  labels:
    {{- include "kiranamart-lib.labels" . | nindent 4 }}
spec:
  replicas: {{ $c.replicas | default 1 }}
  revisionHistoryLimit: 3
  selector:
    matchLabels:
      {{- include "kiranamart-lib.selectorLabels" . | nindent 6 }}
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxUnavailable: 0
      maxSurge: 1
  template:
    metadata:
      labels:
        {{- include "kiranamart-lib.labels" . | nindent 8 }}
    spec:
      automountServiceAccountToken: false
      {{- with $ctx.Values.imagePullSecrets }}
      imagePullSecrets:
        {{- toYaml . | nindent 8 }}
      {{- end }}
      securityContext:
        runAsNonRoot: true
        {{- with $ctx.Values.podSecurityContext }}
        {{- toYaml . | nindent 8 }}
        {{- end }}
      terminationGracePeriodSeconds: {{ $c.terminationGracePeriodSeconds | default 30 }}
      containers:
        - name: {{ .component }}
          image: {{ include "kiranamart-lib.image" $ctx }}
          imagePullPolicy: IfNotPresent
          {{- with $c.command }}
          command:
            {{- toYaml . | nindent 12 }}
          {{- end }}
          {{- include "kiranamart-lib.envBlock" . | nindent 10 }}
          {{- if $c.port }}
          ports:
            - name: http
              containerPort: {{ $c.port }}
              protocol: TCP
          {{- end }}
          {{- with $c.probes }}
          startupProbe:
            httpGet: { path: {{ .liveness }}, port: http }
            periodSeconds: 5
            failureThreshold: 30
          livenessProbe:
            httpGet: { path: {{ .liveness }}, port: http }
            periodSeconds: 15
            timeoutSeconds: 3
          readinessProbe:
            httpGet: { path: {{ .readiness }}, port: http }
            periodSeconds: 10
            timeoutSeconds: 3
          {{- end }}
          securityContext:
            {{- include "kiranamart-lib.containerSecurity" . | nindent 12 }}
          resources:
            {{- toYaml ($c.resources | default dict) | nindent 12 }}
{{- end -}}

{{- define "kiranamart-lib.service" -}}
apiVersion: v1
kind: Service
metadata:
  name: {{ include "kiranamart-lib.fullname" .ctx }}-{{ .component }}
  labels:
    {{- include "kiranamart-lib.labels" . | nindent 4 }}
spec:
  type: ClusterIP
  selector:
    {{- include "kiranamart-lib.selectorLabels" . | nindent 4 }}
  ports:
    - name: http
      port: {{ .c.port }}
      targetPort: http
      protocol: TCP
{{- end -}}

{{- define "kiranamart-lib.ingress" -}}
{{- $host := include "kiranamart-lib.host" . -}}
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: {{ include "kiranamart-lib.fullname" .ctx }}-{{ .component }}
  labels:
    {{- include "kiranamart-lib.labels" . | nindent 4 }}
  {{- with .c.ingress.clusterIssuer }}
  annotations:
    # cert-manager (KAN-35) gets a Let's Encrypt certificate for the host.
    cert-manager.io/cluster-issuer: {{ . }}
  {{- end }}
spec:
  ingressClassName: {{ .c.ingress.className | default "traefik" }}
  {{- if .c.ingress.clusterIssuer }}
  tls:
    - hosts: [{{ $host }}]
      secretName: {{ include "kiranamart-lib.fullname" .ctx }}-{{ .component }}-tls
  {{- end }}
  rules:
    - host: {{ $host }}
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: {{ include "kiranamart-lib.fullname" .ctx }}-{{ .component }}
                port:
                  name: http
{{- end -}}


{{/*
KAN-30 PR previews: the preview app owns its namespace (Namespace + ResourceQuota in the release),
so Argo CD deletes the whole namespace when the PR closes. sealedEnv renders the envFromSecret
Secret from a cluster-wide SealedSecret (sealed once with kubeseal --scope cluster-wide).
Normal envs leave both off: their namespace and secrets live in platform/<env>/.
*/}}
{{- define "kiranamart-lib.previewExtras" -}}
{{- with .Values.ownNamespace }}
{{- if .enabled }}
---
apiVersion: v1
kind: Namespace
metadata:
  name: {{ $.Release.Namespace }}
  labels:
    app.kubernetes.io/part-of: kiranamart
    kiranamart.io/preview: "true"
{{- with .quota }}
---
apiVersion: v1
kind: ResourceQuota
metadata:
  name: preview-quota
  namespace: {{ $.Release.Namespace }}
spec:
  hard:
    {{- toYaml . | nindent 4 }}
{{- end }}
{{- end }}
{{- end }}
{{- if and .Values.envFromSecret .Values.sealedEnv }}
{{- with .Values.sealedEnv.encryptedData }}
---
apiVersion: bitnami.com/v1alpha1
kind: SealedSecret
metadata:
  name: {{ $.Values.envFromSecret }}
  annotations:
    sealedsecrets.bitnami.com/cluster-wide: "true"
spec:
  encryptedData:
    {{- toYaml . | nindent 4 }}
  template:
    metadata:
      name: {{ $.Values.envFromSecret }}
      annotations:
        sealedsecrets.bitnami.com/cluster-wide: "true"
{{- end }}
{{- end }}
{{- end -}}

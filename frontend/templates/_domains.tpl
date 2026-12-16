
{{- define "frontend.domainSeparator" -}}
{{- if .Values.singleSubdomain -}}
-
{{- else -}}
.
{{- end -}}
{{- end -}}

{{- define "frontend.domain" -}}
{{- $projectName := regexReplaceAll "[^[:alnum:]]" (.Values.projectName | default .Release.Namespace) "-"  | trimSuffix "-" | lower }}
{{- $projectNameHash := sha256sum $projectName | trunc 3 }}
{{- $projectName := (ge (len $projectName) 30) | ternary (print ($projectName | trunc 27) $projectNameHash ) $projectName}}

{{- $environmentName := regexReplaceAll "[^[:alnum:]]" (.Values.environmentName | default .Release.Name) "-" | trimSuffix "-" | lower }}
{{- $environmentNameHash := sha256sum $environmentName | trunc 3 }}
{{- if .prefix -}}
{{- $maxEnvironmentNameLength := int (sub 61 (add (len .Values.clusterDomain) (len $projectName) (len .prefix))) }}
{{- $environmentName := (ge (len $environmentName) $maxEnvironmentNameLength) | ternary (print ($environmentName | trunc (int (sub $maxEnvironmentNameLength 3))) $environmentNameHash) $environmentName -}}
{{ .prefix }}{{ include "frontend.domainSeparator" . }}{{ $environmentName }}{{ include "frontend.domainSeparator" . }}{{ $projectName }}.{{ .Values.clusterDomain }}
{{- else -}}
{{- $maxEnvironmentNameLength := int (sub 62 (add (len .Values.clusterDomain) (len $projectName))) }}
{{- $environmentName := (ge (len $environmentName) $maxEnvironmentNameLength) | ternary (print ($environmentName | trunc (int (sub $maxEnvironmentNameLength 3))) $environmentNameHash) $environmentName -}}
{{ $environmentName }}{{ include "frontend.domainSeparator" . }}{{ $projectName }}.{{ .Values.clusterDomain }}
{{- end -}}
{{- end -}}

{{- define "frontend.referenceEnvironment" -}}
{{ regexReplaceAll "[^[:alnum:]]" .Values.referenceData.referenceEnvironment "-" | lower | trunc 50 | trimSuffix "-" }}
{{- end -}}

{{- define "frontend.environment.hostname" -}}
{{ regexReplaceAll "[^[:alnum:]]" (.Values.environmentName | default .Release.Name) "-" | lower | trunc 50 | trimSuffix "-" }}
{{- end -}}

# SSH-related hosts
{{- define "frontend.jumphost" -}}
www-admin@ssh.{{ .Values.clusterDomain }}
{{- end -}}

# SSH host of a service's shell, called with (dict "root" $ "service" <service name>). With shell.gitAuth.mode bridge, the
# SSH gateway form (silta-cluster gitAuth.mode bridge: the shell in the user name); otherwise the in-cluster name,
# reached through the jump host.
{{- define "frontend.sshHost" -}}
{{- $shell := printf "%s-shell-%s.%s" (include "frontend.environment.hostname" .root) .service .root.Release.Namespace -}}
{{- if eq .root.Values.shell.gitAuth.mode "bridge" -}}
{{ $shell }}@ssh.{{ .root.Values.clusterDomain }}
{{- else -}}
www-admin@{{ $shell }}
{{- end -}}
{{- end -}}

# ssh's jump-host option, with a leading space; the gateway needs none.
{{- define "frontend.sshJump" -}}
{{- if ne .Values.shell.gitAuth.mode "bridge" }} -J {{ include "frontend.jumphost" . }}{{ end -}}
{{- end -}}

# rsync's remote shell option, with a trailing space; the gateway needs none.
{{- define "frontend.rsyncShell" -}}
{{- if ne .Values.shell.gitAuth.mode "bridge" }}-e 'ssh -A -J {{ include "frontend.jumphost" . }}' {{ end -}}
{{- end -}}

{{- define "frontend.endpoint" }}
{{- if .Values.varnish.enabled }}
{{- .Release.Name }}-varnish.{{ .Release.Namespace }}.svc.cluster.local:80
{{- else -}}
{{- .Release.Name }}-nginx.{{ .Release.Namespace }}.svc.cluster.local:80
{{- end -}}
{{- end -}}

{{- define "frontend.servicename" }}
{{- if .Values.varnish.enabled }}
{{- .Release.Name }}-varnish
{{- else -}}
{{- .Release.Name }}-nginx
{{- end -}}
{{- end -}}
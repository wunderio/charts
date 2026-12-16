{{- define "silta-release.release-cr" -}}
{{- $root := .root -}}
{{- $release := index $root.Values "silta-release" | default dict -}}
{{- $downscaler := $release.downscaler | default dict -}}
{{- if and ($root.Capabilities.APIVersions.Has "silta.wdr.io/v1") $downscaler.enabled -}}
{{- $nginx := .nginx | default dict -}}
{{- $basicauth := $nginx.basicauth | default dict -}}
{{- $auth := $downscaler.basicAuth | default dict -}}
{{- if and (not $auth.password) (not $basicauth.existingSecret) -}}
{{- $auth = $basicauth.credentials | default dict -}}
{{- end -}}
{{- $ips := list -}}
{{- $noauthips := $nginx.noauthips -}}
{{- if kindIs "map" $noauthips -}}
{{- range $key, $ip := $noauthips -}}{{- $ips = append $ips (toString $ip) -}}{{- end -}}
{{- else if kindIs "slice" $noauthips -}}
{{- range $noauthips -}}{{- $ips = append $ips (toString .) -}}{{- end -}}
{{- else if $noauthips -}}
{{- $ips = append $ips (toString $noauthips) -}}
{{- end -}}
apiVersion: silta.wdr.io/v1
kind: Release
metadata:
  name: {{ $root.Release.Name }}
  labels:
    {{- .labels | trim | nindent 4 }}
spec:
  releaseName: {{ $root.Release.Name | quote }}
  branchName: {{ $release.branchName | default "" | quote }}
  downscaler:
    {{- if $auth.password }}
    basicAuth:
      username: {{ $auth.username | default "" | toString | quote }}
      passwordSha256: {{ printf "%s:%s" $root.Release.Name (toString $auth.password) | sha256sum | quote }}
    {{- end }}
    noAuthIPs: {{ $ips | toJson }}
    placeholderTemplate: {{ dig "placeholder" "template" "" $downscaler | toString | toJson }}
{{- end -}}
{{- end -}}

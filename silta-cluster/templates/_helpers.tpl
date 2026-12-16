{{- define "silta-cluster.cert-manager-api-version" }}
{{- if ( .Capabilities.APIVersions.Has "cert-manager.io/v1" ) }}
cert-manager.io/v1
{{- else }}
certmanager.k8s.io/v1alpha1
{{- end }}
{{- end }}

{{- define "silta-cluster.cert-manager-solver-http01" }}
{{- if ( .Capabilities.APIVersions.Has "cert-manager.io/v1" ) }}
solvers:
- http01:
    ingress: {}
{{- else -}}
http01: {}
{{- end -}}
{{- end }}

{{- define "silta-cluster.ingress-api-version" }}
{{- if and ( ge $.Capabilities.KubeVersion.Major "1") ( ge $.Capabilities.KubeVersion.Minor "18" ) }}
networking.k8s.io/v1
{{- else }}
networking.k8s.io/v1beta1
{{- end }}
{{- end }}

{{- define "silta-cluster.priorityclass-api-version" }}
{{- if and ( ge $.Capabilities.KubeVersion.Major "1") ( ge $.Capabilities.KubeVersion.Minor "21" ) }}
scheduling.k8s.io/v1
{{- else }}
scheduling.k8s.io/v1beta1
{{- end }}
{{- end }}

{{- define "silta-cluster.cron-api-version" }}
{{- if and ( ge $.Capabilities.KubeVersion.Major "1") ( ge $.Capabilities.KubeVersion.Minor "21" ) }}
batch/v1
{{- else }}
batch/v1beta1
{{- end }}
{{- end }}

{{- /* Credentials kept out of pod specs. Each renders the data of a component's <release>-<component>-env Secret. */}}
{{- define "silta-cluster.deploymentRemover.envSecretData" -}}
WEBHOOKS_SECRET: {{ required "A valid .Values.deploymentRemover.webhooksSecret entry required!" .Values.deploymentRemover.webhooksSecret | toString | b64enc | quote }}
{{- end }}

{{- define "silta-cluster.hub.envSecretData" -}}
SILTA_HUB_KEY: {{ .Values.hub.accessKey | default "" | toString | b64enc | quote }}
{{- end }}

{{- define "silta-cluster.sshKeyServer.envSecretData" -}}
GITAUTH_API_TOKEN: {{ required "A valid .Values.sshKeyServer.gitauthApiToken entry required!" .Values.sshKeyServer.gitauthApiToken | toString | b64enc | quote }}
KEYS_SERVER_API_PASSWORD: {{ required "A valid .Values.sshKeyServer.apiPassword entry required!" .Values.sshKeyServer.apiPassword | toString | b64enc | quote }}
{{- end }}

{{- define "silta-cluster.gitAuth.envSecretData" -}}
GITAUTH_PASSWORD: {{ .Values.gitAuth.keyserver.password | default .Values.sshKeyServer.apiPassword | default "" | toString | b64enc | quote }}
{{- end }}

{{- /* "true" when the jumpserver's GITAUTH_PASSWORD comes from its own Secret, not from gitAuth.keyserver.existingSecret or sshKeyServer.existingSecret. */}}
{{- define "silta-cluster.gitAuth.envSecretEnabled" -}}
{{- $k := .Values.gitAuth.keyserver -}}
{{- if and $k.enabled (not $k.existingSecret) (or $k.password (not .Values.sshKeyServer.existingSecret)) }}true{{ end -}}
{{- end }}

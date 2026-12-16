{{- define "frontend.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Resolve an image value that may be either a plain string ("registry/repo:tag")
or a map with .repository and .tag fields. This enables backward-compatible
support for ArgoCD Image Updater which writes split repository/tag values.
*/}}
{{- define "frontend.image" -}}
{{- if kindIs "map" . -}}
{{- printf "%s:%s" .repository .tag -}}
{{- else -}}
{{- . -}}
{{- end -}}
{{- end -}}

{{- define "frontend.release_selector_labels" }}
app: {{ .Values.app | quote }}
release: {{ .Release.Name }}
{{- end }}

{{- define "frontend.release_labels" }}
{{- include "frontend.release_selector_labels" . }}
app.kubernetes.io/name: {{ .Values.app | quote }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ template "frontend.chart" . }}
{{- end }}

{{- define "frontend.basicauth" }}
{{- if .Values.nginx.basicauth.enabled }}
satisfy any;
allow 127.0.0.1;
{{- range .Values.nginx.noauthips }}
allow {{ . }};
{{- end }}
deny all;
auth_basic "Restricted";
auth_basic_user_file /etc/nginx/.htaccess;
{{- end }}
{{- end }}

{{- define "frontend.security_headers" }}
## https://www.owasp.org/index.php/List_of_useful_HTTP_headers.
{{- range $header, $value := .Values.nginx.security_headers }}
{{- if $value }}
add_header                  {{ $header }} {{ $value }};
{{- end }}
{{- end }}
add_header                  Strict-Transport-Security "max-age=31536000; {{ .Values.nginx.hsts_include_subdomains }} preload" always;
{{- if .Values.nginx.content_security_policy }}
add_header                  Content-Security-Policy "{{ .Values.nginx.content_security_policy }}" always;
{{- end }}
{{- end }}

{{- define "frontend.tolerations" }}
{{- range $key, $label := $ }}
- key: {{ $key }}
  operator: Equal
  value: {{ $label }}
{{- end }}
{{- end }}

{{- define "frontend.backup.create-destination-path" -}}
set -ex

# Generate the id of the backup.
BACKUP_ID=`date +%Y-%m-%d-%H-%M-%S`
BACKUP_LOCATION="/backup_archive"

# Related issue: https://github.com/rclone/rclone/issues/3453
mkdir -p "${BACKUP_LOCATION}/${BACKUP_ID}"; touch "${BACKUP_LOCATION}/${BACKUP_ID}/.anchor"

ln -s "${BACKUP_LOCATION}/${BACKUP_ID}" /backups/current
{{- end }}

{{- define "frontend.backup.copy-mounts" -}}
set -e

# Exit code 24 means files vanished during the copy. Apps delete temp files
# while the backup runs, so this is not an error. Any other failure still stops
# the job.
rsync_status=0
rsync -az /values_mounts/ /backups/current/ || rsync_status=$?
if [ "$rsync_status" -eq 24 ]; then
  echo "rsync: some files vanished during the copy, continuing"
elif [ "$rsync_status" -ne 0 ]; then
  exit "$rsync_status"
fi
{{- end }}

{{- define "services.env" }}
{{- $service := .service -}}
- name: 'PORT'
  value: {{ default .Values.serviceDefaults.port $service.port | quote }}
- name: PROJECT_NAME
  value: "{{ .Values.projectName | default .Release.Namespace }}"
- name: 'ENVIRONMENT_DOMAIN'
  value: {{ template "frontend.domain" . }}
- name: 'RELEASE_NAME'
  value: {{ .Release.Name | quote }}
{{- range $index, $service := .Values.services }}
- name: "{{ $index }}_HOST"
  value: "{{ $.Release.Name }}-{{ $index }}:{{ default $.Values.serviceDefaults.port $service.port }}"
{{- end }}
{{- if .Values.timezone }}
- name: TZ
  value: {{ .Values.timezone | quote }}
{{- end }}
# Elasticsearch
{{- if .Values.elasticsearch.enabled }}
- name: ELASTICSEARCH_HOST
  value: {{ .Release.Name }}-es
{{- end }}
# RabbitMQ
{{- if .Values.rabbitmq.enabled }}
- name: RABBITMQ_HOST
  value: {{ .Release.Name }}-rabbitmq
{{- end }}
# MariaDB
{{- if .Values.mariadb.enabled }}
- name: MARIADB_DB_USER
  value: "{{ .Values.mariadb.db.user }}"
- name: MARIADB_DB_NAME
  value: "{{ .Values.mariadb.db.name }}"
- name: MARIADB_DB_HOST
  value: {{ .Release.Name }}-mariadb
- name: MARIADB_DB_PASS
  valueFrom:
    secretKeyRef:
      name: {{ .Release.Name }}-mariadb
      key: mariadb-password
{{- end }}
{{- if and .Values.mariadb.enabled ( eq .Values.db.primary "mariadb" ) }}
- name: DB_USER
  value: "{{ .Values.mariadb.db.user }}"
- name: DB_NAME
  value: "{{ .Values.mariadb.db.name }}"
- name: DB_HOST
  value: {{ .Release.Name }}-mariadb
- name: DB_PASS
  valueFrom:
    secretKeyRef:
      name: {{ .Release.Name }}-mariadb
      key: mariadb-password
{{- end }}
# MariaDB HA
{{- if index ( index .Values "mariadb-ha" ) "enabled" }}
- name: MARIADB_HA_DB_USER
  value: "{{ (index .Values "mariadb-ha").db.user }}"
- name: MARIADB_HA_DB_NAME
  value: "{{ (index .Values "mariadb-ha").db.name }}"
- name: MARIADB_HA_DB_HOST
  value: {{ .Release.Name }}-mariadb-ha-primary
- name: MARIADB_HA_DB_PASS
  valueFrom:
    secretKeyRef:
      name: {{ .Release.Name }}-mariadb-ha
      key: password
{{- end }}
{{- if and ( index ( index .Values "mariadb-ha" ) "enabled" ) ( eq .Values.db.primary "mariadb-ha" ) }}
- name: DB_USER
  value: "root"
- name: DB_NAME
  value: "{{ (index .Values "mariadb-ha").db.name }}"
- name: DB_HOST
  value: {{ .Release.Name }}-mariadb-ha-primary
- name: DB_PASS
  valueFrom:
    secretKeyRef:
      name: {{ .Release.Name }}-mariadb-ha
      key: root-password
{{- end }}
# MongoDB
{{- if .Values.mongodb.enabled }}
- name: MONGODB_HOST
  value: {{ .Release.Name }}-mongodb
{{- end }}
# Shell / Gitauth
{{ if .Values.shell.enabled -}}
{{- $keyserverSecret := .Values.shell.gitAuth.keyserver.existingSecret | default (printf "%s-secrets-shell" .Release.Name) -}}
- name: GITAUTH_URL
  value: {{ .Values.shell.gitAuth.keyserver.url | default (printf "https://keys.%s/api/1/git-ssh-keys" .Values.clusterDomain) | quote }}
- name: GITAUTH_USERNAME
  valueFrom:
    secretKeyRef:
      name: {{ $keyserverSecret }}
      key: keyserver.username
- name: GITAUTH_PASSWORD
  valueFrom:
    secretKeyRef:
      name: {{ $keyserverSecret }}
      key: keyserver.password
- name: GITAUTH_SCOPE
  value: {{ .Values.shell.gitAuth.repositoryUrl }}
- name: OUTSIDE_COLLABORATORS
  value: {{ .Values.shell.gitAuth.outsideCollaborators | default true | quote }}
{{- end }}
{{- if .Values.redis.enabled }}
{{- if contains "redis" .Release.Name -}}
{{- fail "Do not use 'redis' in release name or deployment will fail" -}}
{{- end }}
{{- if eq .Values.redis.auth.password "" }}
{{- fail ".Values.redis.auth.password value required." }}
{{- end }}
- name: REDIS_HOST
  value: {{ .Release.Name }}-redis-master
- name: REDIS_PASS
  valueFrom:
    secretKeyRef:
      name: {{ .Release.Name }}-redis
      key: redis-password
{{- end }}
# Proxy
{{ $proxy := ( index .Values "silta-release" ).proxy }}
{{ if $proxy.enabled }}
# The http_proxy needs to be defined in lowercase.
# The HTTPS_PROXY needs to be defined in uppercase.
# It is recommended to define both in both cases.
- name: http_proxy
  value: "{{ $proxy.url }}:{{ $proxy.port }}"
- name: HTTP_PROXY
  value: "{{ $proxy.url }}:{{ $proxy.port }}"
- name: https_proxy
  value: "{{ $proxy.url }}:{{ $proxy.port }}"
- name: HTTPS_PROXY
  value: "{{ $proxy.url }}:{{ $proxy.port }}"
- name: no_proxy
  value: .svc.cluster.local,{{ .Release.Name }}-mongodb,{{ .Release.Name }}-redis,{{ .Release.Name }}-es{{ if $proxy.no_proxy }},{{$proxy.no_proxy}}{{ end }}
- name: NO_PROXY
  value: .svc.cluster.local,{{ .Release.Name }}-mongodb,{{ .Release.Name }}-redis,{{ .Release.Name }}-es{{ if $proxy.no_proxy }},{{$proxy.no_proxy}}{{ end }}
{{- end -}}
{{ if .Values.instana.enabled -}}
# Instana
- name: INSTANA_AGENT_HOST
  valueFrom:
    fieldRef:
      fieldPath: status.hostIP
{{- end }}
{{- if .Values.mailhog.enabled }}
{{- if contains "mailhog" .Release.Name -}}
{{- fail "Do not use 'mailhog' in release name or deployment will fail" -}}
{{- end }}
- name: MAILHOG_ADDRESS
  value: "{{ .Release.Name }}-mailhog:1025"
{{- end }}
{{- if .Values.mailpit.enabled }}
{{- if contains "mailpit" .Release.Name -}}
{{- fail "Do not use 'mailpit' in release name or deployment will fail" -}}
{{- end }}
- name: MAILPIT_ADDRESS
  value: "{{ .Release.Name }}-mailpit-smtp:25"
{{- end }}
{{- if .Values.varnish.enabled }}
- name: VARNISH_ADMIN_HOST
  value: {{ .Release.Name }}-varnish
- name: VARNISH_ADMIN_PORT
  value: "6082"
- name: VARNISH_CONTROL_KEY
  valueFrom:
    secretKeyRef:
      name: {{ .Release.Name }}-secrets-varnish
      key: control_key
{{- end }}
{{- end }}

{{- define "ingress.api-version" }}
{{- if and ( ge $.Capabilities.KubeVersion.Major "1") ( ge $.Capabilities.KubeVersion.Minor "18" ) }}
networking.k8s.io/v1
{{- else }}
networking.k8s.io/v1beta1
{{- end }}
{{- end }}

{{- define "frontend.cron.api-version" }}
{{- if and ( ge $.Capabilities.KubeVersion.Major "1") ( ge $.Capabilities.KubeVersion.Minor "21" ) }}
batch/v1
{{- else }}
batch/v1beta1
{{- end }}
{{- end }}

{{- define "frontend.cron.timezone-support" }}
{{- if and ( ge $.Capabilities.KubeVersion.Major "1") ( ge $.Capabilities.KubeVersion.Minor "25" ) }}true
{{- else }}false
{{- end }}
{{- end }}

{{- define "frontend.autoscaling.api-version" }}
{{- if and ( ge $.Capabilities.KubeVersion.Major "1") ( ge $.Capabilities.KubeVersion.Minor "23" ) }}
autoscaling/v2
{{- else }}
autoscaling/v2beta1
{{- end }}
{{- end }}

{{- define "silta-cluster.rclone.has-provisioner" }}
{{- if ( $.Capabilities.APIVersions.Has "silta.wdr.io/v1" ) }}true
{{- else }}false
{{- end }}
{{- end }}

{{- define "frontend.imagePullSecrets" }}
{{- if or .Values.imagePullSecrets .Values.imagePullSecret }}
imagePullSecrets:
{{- if .Values.imagePullSecrets }}
{{ .Values.imagePullSecrets | toYaml }}
{{- end }}
{{- if .Values.imagePullSecret }}
- name: {{ .Release.Name }}-registry
{{- end }}
{{- end }}
{{- end }}

{{- define "silta-cluster.traefik3.enabled" }}
{{- if ( $.Capabilities.APIVersions.Has "traefik.io/v1alpha1" ) }}true
{{- else }}false
{{- end }}
{{- end }}

{{- define "frontend.serviceAccountName" }}
{{- if .Values.serviceAccount.name }}
{{- .Values.serviceAccount.name }}
{{- else }}
{{- .Release.Name }}-sa
{{- end }}
{{- end }}

{{/*
Name of the Secret holding the Signal Sciences agent keys (signalsciences_accesskeyid,
signalsciences_secretaccesskey).
*/}}
{{- define "frontend.signalsciences.secretName" -}}
{{ .Values.signalsciences.existingSecret | default (printf "%s-secrets-frontend" .Release.Name) }}
{{- end }}

{{/*
Name of the Secret holding the nginx basic auth user file (key ".htaccess").
*/}}
{{- define "frontend.basicauth.secretName" -}}
{{ .Values.nginx.basicauth.existingSecret | default (printf "%s-secrets-frontend" .Release.Name) }}
{{- end }}

{{- /* "true" when an env value is a plain scalar (or null). */}}
{{- define "services.envIsPlain" -}}
{{- if or (kindIs "string" .) (kindIs "int" .) (kindIs "int64" .) (kindIs "float64" .) (kindIs "bool" .) (kindIs "invalid" .) }}true{{ end -}}
{{- end }}

{{- /* The service's env entries that go into its Secret, as YAML (name: value). Args: dict Values, Release, service. */}}
{{- define "services.envSecretData" -}}
{{- $data := dict -}}
{{- /* Names the chart sets itself in services.env (PORT, RELEASE_NAME, <service>_HOST, ...). An env entry with one of these names stays a plain value, as before 1.40.0: a secretKeyRef next to the chart's own value gives the container a duplicate name with both value and valueFrom, which Kubernetes can't patch. */}}
{{- $chartOwned := dict -}}
{{- range regexFindAll "(?m)^\\s*- name: ['\"]?[^'\"\\s]+" (include "services.env" .) -1 -}}
{{- $_ := set $chartOwned (regexReplaceAll "^\\s*- name: ['\"]?" . "") true -}}
{{- end -}}
{{- range $key, $val := (.service | default dict).env -}}
{{- if and (include "services.envIsPlain" $val) (not (hasKey $chartOwned (toString $key))) -}}
{{- $str := ternary "" (toString $val) (kindIs "invalid" $val) -}}
{{- if not (contains "$(" $str) -}}
{{- if not (regexMatch "^[-._a-zA-Z0-9]+$" (toString $key)) -}}
{{- fail (printf "env %q can't be stored in a Secret (keys may only contain letters, digits, '-', '_' and '.'); keep it plain with {value: ...}" $key) -}}
{{- end -}}
{{- $_ := set $data (toString $key) $str -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- toYaml $data -}}
{{- end }}

{{- /* The service's own env entries for a container. Args: dict Values, Release, serviceName, service. */}}
{{- define "services.userEnv" -}}
{{- $secret := fromYaml (include "services.envSecretData" .) -}}
{{- $secretName := printf "%s-%s-env" .Release.Name .serviceName -}}
{{- range $key, $val := (.service | default dict).env }}
- name: {{ $key }}
{{- if hasKey $secret (toString $key) }}
  valueFrom:
    secretKeyRef:
      name: {{ $secretName }}
      key: {{ $key }}
{{- else if include "services.envIsPlain" $val }}
  value: {{ $val | quote }}
{{- else }}
  {{ $val | toYaml | indent 2 | trim }}
{{- end }}
{{- end }}
{{- end }}

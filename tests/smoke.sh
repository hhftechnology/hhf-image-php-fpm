#!/bin/sh
set -eu
image=${1:?usage: smoke.sh IMAGE}
test "$(docker image inspect "$image" --format '{{.Config.User}}')" = "1000:1000"
container=hhf-fpm-smoke-$$
trap 'docker rm -f "$container" >/dev/null 2>&1 || true' EXIT
docker run --rm --network none --read-only --cap-drop ALL --security-opt no-new-privileges --tmpfs /tmp:rw,nodev,nosuid,noexec,mode=1777 --entrypoint php-fpm "$image" --fpm-config /usr/local/etc/hhf-fpm.conf --test
docker run -d --name "$container" --network none --read-only --cap-drop ALL --security-opt no-new-privileges --tmpfs /tmp:rw,nodev,nosuid,noexec,mode=1777 "$image" >/dev/null
ready=0
for n in $(seq 1 30); do if docker exec "$container" test -S /tmp/php-fpm.sock; then ready=1; break; fi; sleep 1; done
test "$ready" = 1
docker exec -i "$container" php <<'PHP'
<?php
if (!function_exists('posix_geteuid') || posix_geteuid() !== 1000) exit(1);
if (@fsockopen('127.0.0.1',9000,$errno,$errstr,1)) exit(3);
file_put_contents('/tmp/fixture.php','<?php echo "hhf-fastcgi-ok";');
$s=stream_socket_client('unix:///tmp/php-fpm.sock',$errno,$errstr,5);
if (!$s) throw new RuntimeException($errstr);
stream_set_timeout($s,5);
function record($type,$content) { return pack('CCnnCC',1,$type,1,strlen($content),0,0).$content; }
$params='';
foreach (['SCRIPT_FILENAME'=>'/tmp/fixture.php','REQUEST_METHOD'=>'GET','SCRIPT_NAME'=>'/fixture.php','SERVER_PROTOCOL'=>'HTTP/1.1','REQUEST_URI'=>'/fixture.php','GATEWAY_INTERFACE'=>'CGI/1.1'] as $k=>$v) { $params.=chr(strlen($k)).chr(strlen($v)).$k.$v; }
fwrite($s,record(1,pack('nCxxxxx',1,0)).record(4,$params).record(4,'').record(5,''));
$out=''; $ended=false;
while (!feof($s)) {
 $header=fread($s,8); if(strlen($header)!==8) break;
 $h=unpack('Cversion/Ctype/nid/nlen/Cpad/Creserved',$header);
 $content=''; while(strlen($content)<$h['len']) { $part=fread($s,$h['len']-strlen($content)); if($part===false||$part==='') exit(2); $content.=$part; }
 if($h['pad']) fread($s,$h['pad']);
 if($h['type']===6) $out.=$content;
 if($h['type']===3) { $ended=true; break; }
}
if(!$ended || !str_contains($out,'hhf-fastcgi-ok')) { fwrite(STDERR,$out); exit(1); }
echo "PASS: real FastCGI Unix-socket response from rootless FPM\n";
PHP
docker stop --time 10 "$container" >/dev/null
test "$(docker inspect "$container" --format '{{.State.ExitCode}}')" = 0
echo 'PASS: clean FPM shutdown'

#!/bin/rc

rfork e
flag e +

sysname=$1
authdom=$2

fn boot_as_cpu_server {
	9fs 9fat
	cp /n/9fat/plan9.ini /tmp/plan9.ini.orig
	{
		grep -v '^bootargs=' /tmp/plan9.ini.orig
		sed -n 's/^bootargs=/nobootprompt=/p' /tmp/plan9.ini.orig
		echo 'service=cpu'
	} >/n/9fat/plan9.ini
	unmount /n/9fat
}

fn serve_authentication {
	cfg=/n/newfs/cfg/$sysname
	mkdir -p $cfg
	echo 'auth=$sysname' >>$cfg/cpurc
}

fn announce_auth_server {
	ndb=/n/newfs/lib/ndb/local
	cp $ndb /tmp/ndb.local.orig
	entry='sys='$sysname' auth='$sysname' authdom='$authdom
	sed 's/^sys='$sysname' /'$entry' /' /tmp/ndb.local.orig >$ndb
}

boot_as_cpu_server
serve_authentication
announce_auth_server

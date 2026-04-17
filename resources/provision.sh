#!/bin/rc

rfork e
flag e +

secondary_user=$1

fn create_file_server_user {
	echo newuser $secondary_user >>/srv/cwfs.cmd
}

create_file_server_user

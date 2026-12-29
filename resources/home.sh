#!/bin/rc

rfork e
flag e +

profile=$home/lib/profile

fn create_home {
	service=con /sys/lib/newuser
}

fn start_rio_only_with_a_display {
	sed 's/^		rio$/		if(test -d \/dev\/draw) rio/' $profile >/tmp/profile
	cp /tmp/profile $profile
	rm /tmp/profile
}

create_home
start_rio_only_with_a_display

#!/bin/bash
# Records again the answers that the tests of Core use, as they come from the network: gRPC-web frames with gzip.
# And those of the address server, a Pelias, without its own address and without the contact details of venues (addendum).
#   scripts/record.sh <address of a backend> <address of a Pelias>
# Run it by day: the board needs vehicles in real time and the first journey a shared bicycle.
# Only feeds with open data may be in the repository: another one stops the script.
set -euo pipefail
cd "$(dirname "$0")/.."

server="${1:?usage: scripts/record.sh <address of a backend> <address of a Pelias>}"
addresses="${2:?usage: scripts/record.sh <address of a backend> <address of a Pelias>}"
open_feeds='actv-aut|actv-nav|trenitalia|tt-urbano|tt-extra|sta|roma'
recorded=Core/Tests/BackendTests/Recorded
protoc=build/protoc-37.1/bin/protoc
[[ -x "$protoc" ]] || { echo "no protoc: run scripts/generate.sh first"; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# file, method, message (as in <message>Request), question in the text format of protobuf, and what to do with the answer
record() {
    local answer="$work/$1.grpc" text="$work/$1.txt" schema
    schema="Core/Proto/transitmesh/v1/$2.proto"
    "$protoc" --proto_path=Core/Proto --encode="transitmesh.v1.$4Request" "$schema" <<<"$5" >"$work/question"
    { perl -e 'print pack("CN", 0, -s $ARGV[0])' "$work/question"; cat "$work/question"; } >"$work/frame"
    curl --fail --silent --show-error --output "$answer" --data-binary "@$work/frame" \
        --header 'content-type: application/grpc-web+proto' --header 'grpc-accept-encoding: gzip' \
        "$server/transitmesh.v1.$3/$4"
    perl -e 'local $/; open F, $ARGV[0]; $_ = <F>; print substr($_, 5, unpack("xN", $_))' "$answer" | gunzip \
        | "$protoc" --proto_path=Core/Proto --decode="transitmesh.v1.$4Response" "$schema" | ${6:-cat} >"$text"
    if [[ -n "${6:-}" ]]; then
        "$protoc" --proto_path=Core/Proto --encode="transitmesh.v1.$4Response" "$schema" <"$text" | gzip >"$work/message"
        # The status of gRPC comes after the message.
        { perl -e 'print pack("CN", 1, -s $ARGV[0])' "$work/message"; cat "$work/message"
            perl -e 'print pack("CN", 0x80, 15), "grpc-status:0\r\n"'; } >"$answer"
    fi
    # The timing of a journey names every feed that the search has looked at, without data of it.
    if sed '/^timing {/,/^}/d' "$text" | grep 'feed_id: ' | grep -vE "\"($open_feeds)\"" || grep cotral "$text"; then
        echo "$1: not only open feeds"
        exit 1
    fi
}

# file, call, parameters
record_addresses() {
    local answer="$work/$1.json" call="$2" parameter parameters=(--data-urlencode lang=it)
    shift 2
    for parameter in "$@"; do parameters+=(--data-urlencode "$parameter"); done
    curl --fail --silent --show-error --get "${parameters[@]}" "$addresses/v1/$call" \
        | jq --compact-output 'del(.geocoding, .bbox) | .features[] |= del(.bbox)
            | .features[].properties |= with_entries(select(.key | test("gid$|^country|^macroregion|^addendum$") | not))' >"$answer"
}

field() { sed -n "s/^ *$2: \"\(.*\)\"/\1/p" "$work/$1.txt" | head -1; }
stops() { sed "s/\([^ ]*\) \(.*\)/stops { feed_id: \"\1\" stop_id: \"\2\" }/"; }

merano='bbox { min_lon: 11.12 min_lat: 46.65 max_lon: 11.18 max_lat: 46.69 } page_size: 80'
record places-1 mobility MobilityService ListPlacesInBbox "$merano"
record places-2 mobility MobilityService ListPlacesInBbox "$merano page_token: \"$(field places-1 next_page_token)\""
record search mobility MobilityService SearchStops 'query: "merano" limit: 5'

# All of Piazzale Roma in Venice, buses and boats.
record board mobility MobilityService ListDepartures "window_s: 3600 $(stops <<<'actv-nav 5031
actv-aut 6085
actv-nav 5027
actv-nav 5028
actv-nav 5029
actv-nav 5030
actv-nav 5104
actv-nav 5112')"
record places-holding mobility MobilityService GetPlaces "$(stops <<<'actv-nav 5031')"
# Some platforms of Merano, for their alerts.
record board-alerts mobility MobilityService ListDepartures "window_s: 3600 $(stops <<<'sta it:22021:210:51:31039
trenitalia IT::ScheduledStopPoint:railTRENITALIA:830002216
sta it:22021:210:1:1
sta it:22021:210:2:2840')"

# The first trip of the board with real-time data.
perl -ne '
    $feed = $1 if /^    feed_id: "(.*)"/;
    $trip = $1 if /^    trip_id: "(.*)"/;
    $live = 1 if /^    realtime_state: REALTIME_STATE_UPDATED/;
    if ($live && /^    service_date: "(.*)"/) { print "feed_id: \"$feed\" trip_id: \"$trip\" date: \"$1\""; exit }
    $live = 0 if /^  }/;' "$work/board.txt" >"$work/trip"
[[ -s "$work/trip" ]] || { echo "board: nothing in real time now"; exit 1; }
record trip mobility MobilityService GetTrip "$(<"$work/trip")"

record vehicles realtime RealtimeService ListVehiclePositions \
    'bbox { min_lon: 12.31 min_lat: 45.41 max_lon: 12.37 max_lat: 45.445 } page_size: 5000'
# The run of the first boat, the others of its line, and the names of all the lines.
perl -ne '
    $field{$1} = $2 if /^  (feed_id|route_id|trip_id|service_date): (.*)/;
    if (/^}/) { if ($field{trip_id} && $field{feed_id} =~ /actv-nav/) { print map("$_: $field{$_}\n", sort keys %field); exit } %field = () }
    ' "$work/vehicles.txt" >"$work/first"
[[ -s "$work/first" ]] || { echo "vehicles: no boat has a run"; exit 1; }
record trip-followed mobility MobilityService GetTrip "$(grep -v route_id "$work/first" | sed 's/^service_date/date/')"
record vehicles-of-line realtime RealtimeService ListVehiclePositions "$(grep -E 'feed_id|route_id' "$work/first") page_size: 5000"
record lines mobility MobilityService ListRoutes 'feed_id: "actv-nav" page_size: 1000'

# By shared bicycle to the station of Senigallia, then by train to Ancona.
record journey-shared planner PlannerService Plan 'from { lat: 43.7096 lon: 13.2099 } to { lat: 43.607 lon: 13.497 }
    sharing_modes: MODE_BICYCLE max_access_m: 800 leg_alternatives: true walk_steps: true'
# From Mestre to the Lido, with changes between bus or train and boat. Tomorrow, when nothing is in real time yet: the
# tests make vehicles late themselves, and count from the timetable.
tomorrow="$(perl -MPOSIX -e 'print strftime("%Y-%m-%dT10:00:00", localtime(time + 86400))')"
record journeys planner PlannerService Plan "from { lat: 45.4822 lon: 12.2318 } to { lat: 45.417 lon: 12.369 }
    departure: \"$tomorrow\" max_itineraries: 5 leg_alternatives: true walk_steps: true"

# From Mestre to San Marco, both of them places, on the next Monday: the last ride is a boat that can leave from another pier,
# and end at another one.
monday="$(perl -MPOSIX -e 'print strftime("%Y-%m-%dT10:00:00", localtime(time + 86400 * (8 - (localtime)[6])))')"
record journeys-places planner PlannerService Plan "from { lat: 45.493145 lon: 12.245958 } to { lat: 45.433342 lon: 12.342007 }
    from_place { feed_id: \"actv-aut\" stop_id: \"646\" } to_place { feed_id: \"actv-nav\" stop_id: \"5013\" }
    departure: \"$monday\" max_itineraries: 5 leg_alternatives: true walk_steps: true"

# The first journey of a plan, or the first one with a use of the own vehicle.
journey() {
    use="${2:-}" perl -0777 -ne 'print +(grep { /^itineraries/ && /^  vehicle_use: $ENV{use}$/m || !$ENV{use} } split /^(?=itineraries \{)/m)[0]' \
        "$work/$1.txt"
}
# Its rides, for a refresh.
rides() {
    journey "$@" | perl -0777 -ne '
        for (split /^(?=  legs \{)/m) {
            next unless /^  legs/;
            my %leg = /^    (feed_id|trip_id|service_date|from_index|to_index|duration_s|departure): (.*)$/mg;
            if ($leg{trip_id}) { push @rides, {%leg} } elsif (@rides) { $rides[-1]{walk} += $leg{duration_s} // 0 }
        }
        print "ready_at: $rides[0]{departure} alternatives: true\n";
        for my $ride (@rides) {
            print "rides { ", map("$_: " . ($ride->{$_} // 0) . " ", qw(feed_id trip_id service_date from_index to_index)),
                "walk_after_s: ", $ride->{walk} // 0, " }\n";
        }'
}
# The run of the first other departure of its last ride that keeps the connections.
other() {
    journey "$@" | perl -0777 -ne '
        for my $leg (split /^(?=  legs \{)/m) {
            my ($other) = grep { /^    alternatives/ && /^      keeps_connections: true/m } split /^(?=    alternatives \{)/m, $leg;
            %run = $other =~ /^ {6,8}(feed_id|trip_id|service_date): (.*)$/mg if $other;
        }
        print "feed_id: $run{feed_id} trip_id: $run{trip_id} date: $run{service_date}" if %run' >"$work/other"
    [[ -s "$work/other" ]] || { echo "$1: no other departures for it" >&2; exit 1; }
    cat "$work/other"
}

# How the first of the journeys from Mestre to the Lido stands. The tests need two rides in it, with a walk before and after each.
record refresh planner PlannerService RefreshItinerary "$(rides journeys)"
record trip-other mobility MobilityService GetTrip "$(other journeys)"

# With the own bicycle on the next Monday, when nothing of it is in real time. From Spinea to the university in Mestre: the whole
# way, or left at the station. The tests need a train and a bus after that. No bicycle goes into the old town of Venice.
own='mode: MODE_BICYCLE uses: USE_WHOLE_WAY uses: USE_PARK'
details='max_itineraries: 5 leg_alternatives: true walk_steps: true'
record journeys-own-vehicle planner PlannerService Plan "from { lat: 45.492 lon: 12.16 } to { lat: 45.478 lon: 12.255 }
    departure: \"$monday\" $details own_vehicle { $own uses: USE_ON_BOARD }"
record refresh-own-vehicle planner PlannerService RefreshItinerary "$(rides journeys-own-vehicle USE_PARK)
    own_vehicle { mode: MODE_BICYCLE uses: USE_PARK }"
# Home, to where the first journey has left it.
parked="$(journey journeys-own-vehicle USE_PARK | perl -0777 -ne '
    print "parked_at { lat: $1 lon: $2 } parking_id: $3" if /to \{[^{}]*lat: (\S+)\s+lon: (\S+)\s+parking \{\s+parking_id: (".*?")/')"
record journeys-to-own-vehicle planner PlannerService Plan "from { lat: 45.478 lon: 12.255 } to { lat: 45.492 lon: 12.16 }
    departure: \"${monday/T10/T18}\" $details own_vehicle { $own $parked }"
record trip-own-vehicle mobility MobilityService GetTrip "$(other journeys-to-own-vehicle USE_PARK)"
# From Merano to Soprabolzano: on the train and on the cable car, and ridden from one to the other.
record journeys-on-board planner PlannerService Plan "from { lat: 46.675 lon: 11.15 } to { lat: 46.529 lon: 11.406 }
    departure: \"$monday\" $details own_vehicle { $own uses: USE_ON_BOARD }"
record refresh-on-board planner PlannerService RefreshItinerary "$(rides journeys-on-board USE_ON_BOARD)
    own_vehicle { mode: MODE_BICYCLE uses: USE_ON_BOARD }"
only_open_feeds() {
    open="$open_feeds" perl -0777 -ne '
        s/^  connected_feeds: "(?!($ENV{open})")[^"]*"\n//mg;
        print grep { !/^feeds/ || /^  feed_id: "($ENV{open})"/m } grep { !/^attributions.*TEST ONLY/ } split /^(?=[a-z])/m'
}
record info-own-vehicle planner PlannerService GetInfo '' only_open_feeds

senigallia='bbox { min_lon: 13.1 min_lat: 43.6 max_lon: 13.3 max_lat: 43.8 } page_size: 5000'
bergamo='bbox { min_lon: 9.6 min_lat: 45.6 max_lon: 9.8 max_lat: 45.8 } page_size: 5000'
record sharing-stations sharing SharingService ListSharingStations "$senigallia"
record shared-vehicles sharing SharingService ListSharingVehicles "$bergamo"

# As the app asks. A house number, a station of Rome among churches and hotels, a German street of a town.
autocomplete() {
    record_addresses "$1" autocomplete "text=$2" size=20 categories= "focus.point.lat=$3" "focus.point.lon=$4"
}
autocomplete addresses-number 'via piave 12 mestre' 45.48 12.23
autocomplete addresses-station 'roma san pietro' 41.89 12.49
autocomplete addresses-german 'bahnhofstrasse meran' 46.5 11.36
record_addresses address-at reverse point.lat=45.4907 point.lon=12.2355 boundary.circle.radius=0.05 layers=address,street size=1

mv "$work"/*.grpc "$work"/*.json "$recorded/"
du -ch "$recorded"/*.grpc "$recorded"/*.json

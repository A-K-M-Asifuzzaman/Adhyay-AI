# Shared settings for start-demo.sh and stop-demo.sh --instructor.
RUN="$REPO/.demo-run/instructor"
DB=adhyay_instructor_ui06r3
BLOBS="$RUN/blobs"
PORT=8016
AUTH_PORT=9199
AUTH_PROJECT=demo-adhyay-instructor
AUTH_CONFIG="$REPO/scripts/demo/instructor-firebase.json"

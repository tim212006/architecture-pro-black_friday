#!/bin/bash
set -euo pipefail

wait_mongo() {
  local service="$1"
  for _ in $(seq 1 30); do
    if docker compose exec -T "$service" mongosh --quiet --eval 'db.adminCommand("ping").ok' >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  echo "MongoDB service $service did not become ready" >&2
  return 1
}

wait_mongo configSrv
wait_mongo shard1
wait_mongo shard2

docker compose exec -T configSrv mongosh --quiet <<'EOF'
rs.initiate({
  _id: "config_server",
  configsvr: true,
  members: [{ _id: 0, host: "configSrv:27017" }]
})
EOF

docker compose exec -T shard1 mongosh --quiet <<'EOF'
rs.initiate({
  _id: "shard1",
  members: [{ _id: 0, host: "shard1:27017" }]
})
EOF

docker compose exec -T shard2 mongosh --quiet <<'EOF'
rs.initiate({
  _id: "shard2",
  members: [{ _id: 0, host: "shard2:27017" }]
})
EOF

echo "Waiting for replica sets..."
sleep 8

for _ in $(seq 1 30); do
  if docker compose exec -T mongos mongosh --quiet --eval 'db.adminCommand("ping").ok' >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

docker compose exec -T mongos mongosh --quiet <<'EOF'
sh.addShard("shard1/shard1:27017")
sh.addShard("shard2/shard2:27017")
sh.enableSharding("somedb")
sh.shardCollection("somedb.helloDoc", { name: "hashed" })
use somedb
for (let i = 0; i < 1000; i++) {
  db.helloDoc.insertOne({ age: i, name: "ly" + i })
}
print("total=" + db.helloDoc.countDocuments())
EOF

echo "shard1:"
docker compose exec -T shard1 mongosh --quiet <<'EOF'
use somedb
print(db.helloDoc.countDocuments())
EOF

echo "shard2:"
docker compose exec -T shard2 mongosh --quiet <<'EOF'
use somedb
print(db.helloDoc.countDocuments())
EOF

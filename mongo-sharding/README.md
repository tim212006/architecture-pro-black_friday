# mongo-sharding

Стенд задания 2. Приложение `pymongo-api` подключается к роутеру `mongos`. Роутер хранит карту кластера на сервере конфигурации `configSrv` и распределяет коллекцию `somedb.helloDoc` по шардам `shard1` и `shard2`.
Ключ шардирования — хеш поля `name`.

## Запуск

Из каталога `mongo-sharding`:

```bash
docker compose up -d --build
```

Дождитесь, пока контейнеры configSrv, shard1, shard2 и mongos перейдут в состояние Up:

```bash
docker compose ps
```

Инициализируйте replica set сервера конфигурации и обоих шардов:

```bash
docker compose exec -T configSrv mongosh --quiet --eval 'rs.initiate({_id:"config_server", configsvr:true, members:[{_id:0, host:"configSrv:27017"}]})'
docker compose exec -T shard1 mongosh --quiet --eval 'rs.initiate({_id:"shard1", members:[{_id:0, host:"shard1:27017"}]})'
docker compose exec -T shard2 mongosh --quiet --eval 'rs.initiate({_id:"shard2", members:[{_id:0, host:"shard2:27017"}]})'
```
Подождите несколько секунд и проверьте, что каждый набор выбрал PRIMARY:

```bash
docker compose exec -T configSrv mongosh --quiet --eval 'rs.status().members.map(m => m.name + " " + m.stateStr)'
docker compose exec -T shard1 mongosh --quiet --eval 'rs.status().members.map(m => m.name + " " + m.stateStr)'
docker compose exec -T shard2 mongosh --quiet --eval 'rs.status().members.map(m => m.name + " " + m.stateStr)'
```

Ожидаемый результат:

```bash
[ 'configSrv:27017 PRIMARY' ]
[ 'shard1:27017 PRIMARY' ]
[ 'shard2:27017 PRIMARY' ]
```

Добавьте шарды в кластер, включите шардирование базы somedb и коллекции helloDoc:

```bash
docker compose exec -T mongos mongosh --quiet --eval 'sh.addShard("shard1/shard1:27017")'
docker compose exec -T mongos mongosh --quiet --eval 'sh.addShard("shard2/shard2:27017")'
docker compose exec -T mongos mongosh --quiet --eval 'sh.enableSharding("somedb")'
docker compose exec -T mongos mongosh --quiet --eval 'sh.shardCollection("somedb.helloDoc", { name: "hashed" })'
```

Запишите 1000 документов через роутер:

```bash
docker compose exec -T mongos mongosh --quiet <<'EOF'
use somedb
for (let i = 0; i < 1000; i++) {
  db.helloDoc.insertOne({ age: i, name: "ly" + i })
}
print(db.helloDoc.countDocuments())
EOF
```
В конце должно быть напечатано 1000.

## Проверка

Приложение: http://localhost:8080

В ответе должны быть mongo_topology_type: Sharded, mongo_is_mongos: true, collections.helloDoc.documents_count не меньше 1000 и оба шарда в поле shards.

Число документов на каждом шарде:

```bash
docker compose exec -T shard1 mongosh --quiet --eval 'db.getSiblingDB("somedb").helloDoc.countDocuments()'
docker compose exec -T shard2 mongosh --quiet --eval 'db.getSiblingDB("somedb").helloDoc.countDocuments()'
```

Сумма по двум шардам должна совпасть с общим числом документов.

# mongo-sharding-repl

Стенд задания 3. Приложение `pymongo-api` подключается к роутеру `mongos`. Роутер хранит карту кластера на сервере конфигурации `configSrv`. Коллекция `somedb.helloDoc` распределена по шардам `shard1` и `shard2`. Каждый шард — replica set из трёх узлов: один primary и две secondary.

Ключ шардирования — хеш поля `name`.

## Запуск

Команды выполняются из каталога `mongo-sharding-repl`.

```bash
docker compose up -d --build
docker compose ps
```

Дождитесь состояния `Up` у `repl-configSrv`, шести узлов шардов, `repl-mongos` и `repl-pymongo_api`.

Инициализируйте replica set. Команда для сервера конфигурации выполняется по имени сервиса `configSrv`.

```bash
docker compose exec -T configSrv mongosh --quiet --eval 'rs.initiate({_id:"config_server", configsvr:true, members:[{_id:0, host:"repl-configSrv:27017"}]})'
docker compose exec -T shard1-1 mongosh --quiet --eval 'rs.initiate({_id:"shard1", members:[{_id:0, host:"shard1-1:27017"},{_id:1, host:"shard1-2:27017"},{_id:2, host:"shard1-3:27017"}]})'
docker compose exec -T shard2-1 mongosh --quiet --eval 'rs.initiate({_id:"shard2", members:[{_id:0, host:"shard2-1:27017"},{_id:1, host:"shard2-2:27017"},{_id:2, host:"shard2-3:27017"}]})'
```

Подождите несколько секунд и проверьте роли:

```bash
docker compose exec -T configSrv mongosh --quiet --eval 'rs.status().members.map(m => m.name + " " + m.stateStr)'
docker compose exec -T shard1-1 mongosh --quiet --eval 'rs.status().members.map(m => m.name + " " + m.stateStr)'
docker compose exec -T shard2-1 mongosh --quiet --eval 'rs.status().members.map(m => m.name + " " + m.stateStr)'
```

Ожидаемый результат: у `repl-configSrv` статус `PRIMARY`. У каждого шарда один `PRIMARY` и две `SECONDARY`.

Добавьте шарды, включите шардирование и распределите коллекцию:

```bash
docker compose exec -T mongos mongosh --quiet --eval 'sh.addShard("shard1/shard1-1:27017,shard1-2:27017,shard1-3:27017")'
docker compose exec -T mongos mongosh --quiet --eval 'sh.addShard("shard2/shard2-1:27017,shard2-2:27017,shard2-3:27017")'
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

В конце должно быть напечатано `1000`.

## Проверка

Откройте http://localhost:8080

В ответе должны быть `mongo_topology_type: Sharded`, `mongo_is_mongos: true`, `collections.helloDoc.documents_count` не меньше 1000. В `shards` у каждого шарда три адреса.

Число документов на primary каждого шарда:

```bash
docker compose exec -T shard1-1 mongosh --quiet --eval 'db.getSiblingDB("somedb").helloDoc.countDocuments()'
docker compose exec -T shard2-1 mongosh --quiet --eval 'db.getSiblingDB("somedb").helloDoc.countDocuments()'
```

Оба числа больше нуля, их сумма равна 1000. Secondary хранят копию primary, поэтому их отдельно не суммируют.

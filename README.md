# pymongo-api

Финальный стенд — каталог `sharding-repl-cache`. В нём приложение, Redis и MongoDB с шардированием и репликацией.

Промежуточные стенды:

- `mongo-sharding` — шардирование без репликации;
- `mongo-sharding-repl` — шардирование и replica set на каждом шарде.

Итоговая схема заданий 1, 5 и 6 — `task6.drawio`. Архитектурные решения заданий 7–10 — `architecture.md`.

## Как запустить

Команды выполняются из каталога `sharding-repl-cache`.

```shell
docker compose up -d
docker compose ps
```

Дождитесь состояния `Up` у `repl-configSrv`, шести узлов шардов, `repl-mongos`, `redis` и `repl-pymongo_api`.

Инициализируйте replica set, добавьте шарды и запишите данные. Команда для сервера конфигурации выполняется по имени сервиса `configSrv`.

```shell
docker compose exec -T configSrv mongosh --quiet --eval 'rs.initiate({_id:"config_server", configsvr:true, members:[{_id:0, host:"repl-configSrv:27017"}]})'
docker compose exec -T shard1-1 mongosh --quiet --eval 'rs.initiate({_id:"shard1", members:[{_id:0, host:"shard1-1:27017"},{_id:1, host:"shard1-2:27017"},{_id:2, host:"shard1-3:27017"}]})'
docker compose exec -T shard2-1 mongosh --quiet --eval 'rs.initiate({_id:"shard2", members:[{_id:0, host:"shard2-1:27017"},{_id:1, host:"shard2-2:27017"},{_id:2, host:"shard2-3:27017"}]})'
```

Подождите несколько секунд, пока у `repl-configSrv` появится роль `PRIMARY`, а у каждого шарда — один `PRIMARY` и две `SECONDARY`. Затем:

```shell
docker compose exec -T mongos mongosh --quiet --eval 'sh.addShard("shard1/shard1-1:27017,shard1-2:27017,shard1-3:27017")'
docker compose exec -T mongos mongosh --quiet --eval 'sh.addShard("shard2/shard2-1:27017,shard2-2:27017,shard2-3:27017")'
docker compose exec -T mongos mongosh --quiet --eval 'sh.enableSharding("somedb")'
docker compose exec -T mongos mongosh --quiet --eval 'sh.shardCollection("somedb.helloDoc", { name: "hashed" })'
docker compose exec -T mongos mongosh --quiet --eval 'for (let i = 0; i < 1000; i++) db.getSiblingDB("somedb").helloDoc.insertOne({ age: i, name: "ly" + i }); print(db.getSiblingDB("somedb").helloDoc.countDocuments())'
```

В конце должно быть напечатано `1000`.

Подробные проверки лежат в `sharding-repl-cache/README.md`.

## Как проверить

Откройте http://localhost:8080

В ответе должны быть `mongo_topology_type: Sharded`, `mongo_is_mongos: true`, не меньше 1000 документов и `cache_enabled: true`. У каждого шарда три адреса.

Повторный запрос списка пользователей должен выполняться быстрее чем за 0.1 секунды:

```shell
curl -sS -o /dev/null -w 'first: %{time_total}\n' http://localhost:8080/helloDoc/users
curl -sS -o /dev/null -w 'second: %{time_total}\n' http://localhost:8080/helloDoc/users
```

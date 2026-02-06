Ubuntu 常用的腳本
===


# 1_system_Init.sh

系統初始化,update,upgrade, 安裝docker, fail2ban 之類的...並且把ssh default port 關掉

請把 <NAME> <PASSWORD> <PORT>換掉,
1. <NAME> ： 使用者名稱(帳號)
2. <PASSWORD> : 密碼
3. <PORT> : SSH的port

```
$ sudo ./1_system_Init.sh  -u <NAME> -p <PASSWORD> -P <PORT>
```

# 2_check_container.sh

這個檔案要跟 docker-compose.yml 放在一起,用來檢查容器的狀況

```
$ ./2_check_container.sh
```

# 3_security_shells
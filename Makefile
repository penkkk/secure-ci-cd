build:
	docker build -t ci-practice .

run:
	docker run -d --rm -p 8000:8000 --name ci-practice ci-practice

build-push:
	docker build -t osipov.gitlab.yandexcloud.net:5050/nickosipov/ci-practice:test .
	docker push osipov.gitlab.yandexcloud.net:5050/nickosipov/ci-practice:test
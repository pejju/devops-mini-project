// Local pipeline: builds the image and deploys to Docker Desktop's Kubernetes.
pipeline {
    agent any
    environment {
        IMAGE = "task-api:${BUILD_NUMBER}"
    }
    stages {
        stage('Checkout') {
            steps { checkout scm }
        }
        stage('Test') {
            steps {
                dir('app') {
                    sh 'docker build -t $IMAGE .'
                    sh 'docker run --rm $IMAGE python -m pytest -v -p no:cacheprovider'
                }
            }
        }
        stage('Deploy to Kubernetes') {
            steps {
                sh '''
                  kubectl apply -f k8s/app.yaml
                  kubectl apply -f k8s/monitoring.yaml
                  kubectl -n devops-mini set image deployment/task-api task-api=$IMAGE
                  kubectl -n devops-mini rollout status deployment/task-api --timeout=120s
                '''
            }
        }
        stage('Smoke test') {
            steps {
                sh 'kubectl -n devops-mini run smoke-$BUILD_NUMBER --rm -i --restart=Never --image=curlimages/curl -- curl -fsS http://task-api/health'
            }
        }
    }
    post {
        success { echo 'Deployed: API :30080, Prometheus :30090, Grafana :30030' }
        failure { sh 'kubectl -n devops-mini rollout undo deployment/task-api || true' }
    }
}

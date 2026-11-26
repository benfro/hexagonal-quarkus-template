// Triggered by .gitlab-ci.yml's trigger-deploy stage once it has built and pushed an image tag.
// The Deploy stage below is an intentional placeholder: this is a template repo with no real
// target environment defined anywhere (no k8s manifests, no docker-compose, no SSH config) --
// replace it with whatever actually ships the image where you run this.
pipeline {
    agent any

    parameters {
        string(name: 'IMAGE_TAG', defaultValue: '', description: 'Image tag pushed by GitLab CI (commit short SHA)')
    }

    environment {
        // TODO: point this at the real GitLab Container Registry path, e.g.
        // registry.gitlab.example.com/group/order-service
        REGISTRY_IMAGE = 'CHANGE_ME/order-service'
    }

    stages {
        stage('Pull image') {
            steps {
                sh 'docker pull "${REGISTRY_IMAGE}:${IMAGE_TAG}"'
            }
        }

        stage('Deploy') {
            steps {
                // TODO: replace with the real deploy -- SSH + docker run, kubectl/helm,
                // docker-compose over SSH, etc. Nothing in this repo assumes a specific target.
                echo "Deploy ${REGISTRY_IMAGE}:${IMAGE_TAG} -- not implemented yet"
            }
        }
    }
}

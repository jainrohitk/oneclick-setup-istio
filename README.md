## OneClick Istio up & running in ~15 mins !!
> **ℹ️ Information**  
> <span style="color:cyan">**Purpose of the quick setup guide is to get started with Istio only for lab environments. At the moment this guide doesn't cover mutual TLS authentication & authorizartion policies as they are advance topics. WIP.**</span>

### Prerequisites

Before you begin, ensure you have the following:
- A Kubernetes cluster up and running.
- `kubectl` CLI installed and configured.
- `helm` installed and configured.
- `istioctl` CLI installed. You can download it from the [Istio release page](https://istio.io/latest/docs/setup/getting-started/#download).


### There are few ways you can install istio but in this document we'll see it mainly 3 ways.

1. **Install Istio on your cluster using istioctl.**  
    Run the following command to install Istio with the default profile:
    ```bash
    ./oneclick-install-istio-istioctl.sh
    ```

2. **Install Istio on your cluster using helm.**  
    Run the following command to install Istio using helm:
    ```bash
    ./oneclick-install-istio-helm.sh
    ```
3. **Install Istio on your Azure AKS cluster.**  
    Refer the following script to get Istio on Azure AKS:
    ```bash
    ./oneclick-install-istio-on-aks.sh
    ```
### Steps to Deploy istio addons.

1. **Install Istio addons on your cluster using kubectl.**  
    Run the following command to install Istio addons:
    ```bash
    ./install-addons.sh
    ```

### Install sample applications

1. **Deploy a sample nginx application.**  
    ```bash
    echo "deployment steps are already mentioned in the oneclick install scripts"
    ./deploy.sh
    ```

2. **Verify the deployment.**  
    Check the status of the pods to ensure everything is running:
    ```bash
    kubectl get pods -n default
    ```

3. **Retrieve the external IP.**  
    Retrieve the external IP of the ingress gateway:
    ```bash
    kubectl get svc istio-ingressgateway -n istio-system
    ```
    Or run the below command in the AKS based managed istio setup.
    ```bash
    kubectl -n aks-istio-ingress get svc aks-istio-ingressgateway-external -o jsonpath='{.status.loadBalancer.ingress[0].ip}'
    ```

4. **Test the application.**  
    Open your browser and navigate to `http://<EXTERNAL-IP>` to see the sample nginx application.

    ![sample nginx app](images/nginx-app.jpg)


4. **Check the kiali dashboard.**  
    Open your browser and navigate to `http://localhost:20001/kiali` to see the traffic flow nginx application.
    Note: In the lab environment we setup the kiali as demo environment only. 

    ![Kiali Dashboard](images/traffic-distribution-kiali.jpg)

    ![Kiali Dashboard](images/mesh-view-kiali.jpg)

### Best Practices: 
Follow the below link - https://istio.io/latest/docs/ops/best-practices/

### Cleanup
cleanup steps are mentioned in the individual oneclick-install scripts in the bottom section.
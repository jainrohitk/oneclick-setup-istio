# Refer to: https://istio.io/latest/docs/setup/install/helm/ 
helm repo add istio https://istio-release.storage.googleapis.com/charts
helm repo update

# Note: Kuberbnetes cluster creation is not included in this script.

# Install Istio base chart
echo "---Install Istio base chart---"
helm install istio-base istio/base -n istio-system --set defaultRevision=default --create-namespace

echo "---Validate the installation---"
helm ls -n istio-system

# Install Istio discovery chart
echo "---Install the Istio discovery chart which deploys the istiod service ( Control Plane)---"
helm install istiod istio/istiod -n istio-system --wait

echo "---Validate the installation---"
helm ls -n istio-system

# Install Istio ingress chart
echo "---Install Istio ingress chart---"
kubectl create namespace istio-ingress
helm install istio-ingress istio/gateway -n istio-ingress --wait

# let's replace some variables. (This is required since we are using common files used for multiple scenarios)
sed -i '/istio/s/ aks-istio-ingressgateway-external/ ingress/' ./istio/istio-gateway.yaml
sed -i '/istio/s/ ingressgateway/ ingress/' ./istio/istio-gateway.yaml
sed -i '/namespace/s/ aks-istio-system/ istio-system/' ./istio/istio-gateway.yaml
sed -i '/my-gateway/s/ aks-istio-system/ istio-system/' ./istio/istio-vs.yaml

echo "---To Install Gateway - execute the following command:---"
kubectl apply -f ./istio/istio-gateway.yaml

# To Install Addons - execute the following command: # (Kiali, Prometheus & Grafana).
echo "---Install the addons---"
./install-addons.sh

# Addon Dashboards (Lets install istioctl to work with dashboards)
# echo "---Download Istio latest stable release---"
# curl -L https://istio.io/downloadIstio | sh -
# cd istio-*
# export PATH=$PWD/bin:$PATH


# Use the following commands to get addons URLs
# istioctl dashboard kiali
# istioctl dashboard prometheus
# istioctl dashboard grafana

# Use the following command to get the Kiali Dashboard URL:
# Kiali - http://localhost:20001/kiali
# Prometheus - http://localhost:9090/
# Grafana - http://localhost:3000/

echo "---Install the sample application---"
./deploy.sh

# Access your application using below URL:
  # http://<EXTERNAL-IP>/ 
  # where <EXTERNAL-IP> is the external IP of the ingress gateway service.

  # Use the following command to get the external IP of the ingress gateway service:
  EXTERNALIP=`kubectl -n istio-system get svc istio-ingressgateway -o jsonpath='{.status.loadBalancer.ingress[0].ip}'`
  echo "External IP: $EXTERNALIP"

  # Let's put some test requests to the application:
  watch -n0.5 curl http://$EXTERNALIP>/

  # or use a for loop instead
  for _ in {1..200}; do
    curl http://$EXTERNALIP
  done

# Now open kiali dashboard and check the traffic flow.
istioctl dashboard kiali

# Go to Traffic flow 
  # 1. select the namespace 
  # 2. select the version app graph
  # 3. In the display options, select options, traffic distribution, traffic rate & traffic animation.

## Uninstall Istio
# execute the following command:
    # helm delete istio-ingress -n istio-ingress
    # kubectl delete namespace istio-ingress
    # helm delete istiod -n istio-system
    # helm delete istio-base -n istio-system
    # kubectl -n istio-system delete gw my-gateway
    # kubectl delete namespace istio-system
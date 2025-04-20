# Refer to: https://istio.io/latest/docs/setup/install/istioctl/

# Note: Kuberbnetes cluster creation is not included in this script.

# # Install Istio using istioctl
echo "---Install Istio using istioctl---"
echo "---Download Istio latest stable release---"
curl -L https://istio.io/downloadIstio | sh -
cd istio-*
export PATH=$PWD/bin:$PATH

cat <<EOF > ./my-config.yaml
apiVersion: install.istio.io/v1alpha1
kind: IstioOperator
spec:
  meshConfig:
    accessLogFile: /dev/stdout
EOF

# Install Istio using istioctl
echo "---Install Istio using istioctl---"
echo y | istioctl install -f my-config.yaml

# Validate the installation
echo "---Validate the installation---"
kubectl get pods -n istio-system

# let's replace some variables. (This is required since we are using common files used for multiple scenarios)
chmod 755 ./istio/*.yaml
sed -i '/istio/s/ aks-istio-ingressgateway-external/ ingressgateway/' ./istio/istio-gateway.yaml
sed -i '/istio/s/ ingress / ingressgateway /' ./istio/istio-gateway.yaml
sed -i '/namespace/s/ aks-istio-system/ istio-system/' ./istio/istio-gateway.yaml
sed -i '/my-gateway/s/ aks-istio-system/ istio-system/' ./istio/istio-vs.yaml

echo "---To Install Gateway - execute the following command:---"
kubectl apply -f istio/istio-gateway.yaml

# To Install Addons - execute the following command: # (Kiali, Prometheus & Grafana).
echo "---Install the addons---"
chmod 755 ./install-addons.sh
./install-addons.sh

# Addon Dashboards
# Use the following commands to get addons URLs
istioctl dashboard kiali
istioctl dashboard prometheus
istioctl dashboard grafana

# Use the following command to get the Kiali Dashboard URL:
# Kiali - http://localhost:20001/kiali
# Prometheus - http://localhost:9090/
# Grafana - http://localhost:3000/

echo "---Install the sample application---"
chmod 755 ./apps/*.yaml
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

# To Uninstall Istio - execute the following command:
# istioctl uninstall --purge
# kubectl delete namespace istio-system


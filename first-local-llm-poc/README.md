Make sure docker and nvidia runtime are installed

```bash
sudo apt update
sudo apt install docker.io docker-compose
sudo systemctl enable docker
```


```bash
distribution=$(. /etc/os-release;echo $ID$VERSION_ID) \
&& curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg \
&& curl -s -L https://nvidia.github.io/libnvidia-container/$distribution/libnvidia-container.list | \
  sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
  sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list

sudo apt update
sudo apt install nvidia-container-toolkit
sudo nvidia-ctk runtime configure
sudo systemctl restart docker
```

Test GPU inside docker 

```bash
docker run --rm --gpus all nvidia/cuda:12.3.0-base nvidia-smi
```